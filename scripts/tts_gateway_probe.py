#!/usr/bin/env python3
"""Probe a LAN tts-gateway and optionally pre-generate the app's WAV cache.

The gateway (https://github.com/hintcnuie/tts-gateway) is an optional,
self-hosted service on the local network. This script is the command-line
companion to the settings page; it uses only the Python standard library.

Examples:
    python3 scripts/tts_gateway_probe.py --health
    python3 scripts/tts_gateway_probe.py --voices
    python3 scripts/tts_gateway_probe.py --text 奇观 --out /tmp/qiguan.wav
    python3 scripts/tts_gateway_probe.py --prewarm --voice girl_real
    python3 scripts/tts_gateway_probe.py --prewarm --unit 1 --limit 5 \
        --cache /tmp/ywd-gateway-cache

Cache keys must match TtsService +gatewayCacheKeyForWord:voice:rate:pitch:
    fnv1a64("<word>|Gateway-<voice>|<rate>|<pitch>").wav
The app defaults to rate 145 / pitch 48; pass --key-rate/--key-pitch if the
app settings differ. IndexTTS voices do not support pitch, but pitch stays in
the key to match the app's lookup exactly. IndexTTS currently honors
duration_factor (1/relative-speed) and ignores speed; the script keeps
speed=1.0. Current voices (2026-11-30): girl_real (default), boy_hero,
girl_jie, hero_boy, news_f, villain_m.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

FNV_OFFSET = 1469598103934665603
FNV_PRIME = 1099511628211
MASK64 = (1 << 64) - 1

DEFAULT_BASE = "http://192.168.50.249:8080"
DEFAULT_VOICE = "girl_real"


def fnv1a64(text: str) -> str:
    h = FNV_OFFSET
    for byte in text.encode("utf-8"):
        h ^= byte
        h = (h * FNV_PRIME) & MASK64
    return f"{h:016x}"


def normalize_base(raw: str) -> str:
    base = (raw or "").strip()
    if not base:
        return DEFAULT_BASE
    if "://" not in base:
        base = "http://" + base
    return base.rstrip("/")


def request_json(base: str, path: str, timeout: float = 10.0):
    url = base + path
    with urllib.request.urlopen(url, timeout=timeout) as response:
        return json.loads(response.read().decode("utf-8"))


def synthesize(base: str, text: str, voice: str, duration_factor: float,
               timeout: float, use_cache: bool = True) -> bytes:
    # IndexTTS currently honors duration_factor (>1 slows) and ignores speed;
    # keep speed neutral so the worker cannot double-apply pacing.
    payload = json.dumps(
        {"text": text, "voice": voice, "speed": 1.0,
         "duration_factor": duration_factor, "lang": "ZH", "cache": use_cache}
    ).encode("utf-8")
    request = urllib.request.Request(
        base + "/tts",
        data=payload,
        headers={"Content-Type": "application/json", "Accept": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(request, timeout=timeout) as response:
        data = response.read()
        content_type = response.headers.get("Content-Type", "")
    if not data.startswith(b"RIFF") or data[8:12] != b"WAVE":
        raise ValueError(f"not a WAV response (Content-Type: {content_type})")
    return data


def load_words(data_path: Path, unit: int | None, limit: int | None) -> list[str]:
    data = json.loads(data_path.read_text(encoding="utf-8"))
    words: list[str] = []
    for unit_obj in data.get("units", []):
        if unit is not None and int(unit_obj.get("unit", -1)) != unit:
            continue
        for section in unit_obj.get("sections", []):
            for word in section.get("words", []):
                if isinstance(word, str) and word not in words:
                    words.append(word)
    if limit is not None:
        words = words[:limit]
    return words


def print_health(base: str) -> int:
    health = request_json(base, "/health")
    print(json.dumps(health, ensure_ascii=False, indent=2))
    if not health.get("ok"):
        print("health: gateway reports ok=false", file=sys.stderr)
        return 1
    engines = health.get("engines", {})
    available = [name for name, info in engines.items()
                 if isinstance(info, dict) and info.get("available")]
    print("available engines: " + (", ".join(sorted(available)) or "none"))
    return 0


def print_voices(base: str) -> int:
    voices = request_json(base, "/voices").get("voices", [])
    print(f"voices: {len(voices)}")
    for voice in voices:
        mark = "on " if voice.get("enabled") else "off"
        print(f"  [{mark}] {voice.get('id')}  engine={voice.get('engine')}  "
              f"{voice.get('desc', '')}")
    return 0


def synth_once(base: str, voice: str, duration_factor: float, out: str,
               use_cache: bool = True) -> int:
    audio = synthesize(base, "汉字探险。", voice, duration_factor,
                       timeout=60.0, use_cache=use_cache)
    path = Path(out)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(audio)
    print(f"wrote {path} ({len(audio)} bytes)")
    return 0


def prewarm(args: argparse.Namespace) -> int:
    data_path = Path(args.data)
    if not data_path.exists():
        print(f"word table not found: {data_path}", file=sys.stderr)
        return 2
    words = load_words(data_path, args.unit, args.limit)
    if not words:
        print("no words selected", file=sys.stderr)
        return 2
    cache = Path(args.cache).expanduser()
    cache.mkdir(parents=True, exist_ok=True)
    speed = args.speed if args.speed is not None else max(
        0.5, min(2.0, args.key_rate / 145.0))
    duration_factor = max(0.5, min(2.0, 1.0 / speed))

    print(f"base={args.base_url}")
    print(f"voice={args.voice} speed={speed:.3f} duration_factor={duration_factor:.3f}")
    print(f"server_cache={'off (--fresh)' if args.fresh else 'on'}")
    print(f"cache={cache}")
    print(f"words={len(words)}")
    if not args.dry_run:
        try:
            print_health(args.base_url)
            print_voices(args.base_url)
        except (urllib.error.URLError, ValueError, OSError) as exc:
            print(f"gateway is not reachable: {exc}", file=sys.stderr)
            return 2

    made = skipped = failed = 0
    for index, word in enumerate(words, 1):
        key = fnv1a64(f"{word}|Gateway-{args.voice}|{args.key_rate}|{args.key_pitch}")
        wav_path = cache / f"{key}.wav"
        if wav_path.exists() and not args.force:
            skipped += 1
            print(f"[{index}/{len(words)}] skip {word} -> {wav_path.name}", flush=True)
            continue
        print(f"[{index}/{len(words)}] {word} -> {wav_path.name}", flush=True)
        if args.dry_run:
            continue
        part = wav_path.with_name(wav_path.stem + ".part.wav")
        try:
            started = time.time()
            audio = synthesize(args.base_url, word + "。", args.voice,
                               duration_factor, timeout=args.timeout,
                               use_cache=not args.fresh)
            part.write_bytes(audio)
            os.replace(part, wav_path)
            made += 1
            print(f"  ok {len(audio)} bytes in {time.time() - started:.1f}s",
                  flush=True)
        except (urllib.error.URLError, ValueError, OSError) as exc:
            failed += 1
            print(f"  failed: {exc}", file=sys.stderr, flush=True)
            try:
                part.unlink()
            except OSError:
                pass

    print(f"done: made={made} skipped={skipped} failed={failed}", flush=True)
    return 1 if failed else 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Probe LAN tts-gateway and prewarm the app WAV cache")
    parser.add_argument("--base-url", default=os.environ.get("TTS_GATEWAY_URL", DEFAULT_BASE),
                        help=f"gateway base URL (default {DEFAULT_BASE})")
    parser.add_argument("--voice", default=DEFAULT_VOICE,
                        help="gateway voice id (default girl_real)")
    parser.add_argument("--timeout", type=float, default=60.0,
                        help="per-request timeout seconds (default 60)")
    parser.add_argument("--health", action="store_true", help="print GET /health")
    parser.add_argument("--voices", action="store_true", help="print GET /voices")
    parser.add_argument("--text", default=None,
                        help="synthesize this text once (see --out)")
    parser.add_argument("--out", default="/tmp/tts-gateway-probe.wav",
                        help="output WAV for --text")
    parser.add_argument("--speed", type=float, default=None,
                        help="relative speed 0.5..2.0; sent as "
                             "duration_factor=1/speed (default key-rate/145)")
    parser.add_argument("--prewarm", action="store_true",
                        help="generate every word in the word table")
    parser.add_argument("--data", default="data/小学语文词语表.json",
                        help="word table JSON")
    parser.add_argument("--unit", type=int, default=None, help="only this unit (1-based)")
    parser.add_argument("--limit", type=int, default=None, help="max words")
    parser.add_argument("--key-rate", type=int, default=145,
                        help="app speech rate in the cache key (default 145)")
    parser.add_argument("--key-pitch", type=int, default=48,
                        help="app pitch in the cache key (default 48)")
    parser.add_argument("--cache",
                        default=os.path.expanduser(
                            "~/Library/Application Support/YuwenDictation/tts"),
                        help="app TTS cache directory")
    parser.add_argument("--fresh", action="store_true",
                        help="bypass the gateway server cache (after worker/model updates)")
    parser.add_argument("--force", action="store_true", help="overwrite existing WAVs")
    parser.add_argument("--dry-run", action="store_true", help="print targets only")
    args = parser.parse_args()
    args.base_url = normalize_base(args.base_url)

    try:
        if args.health:
            return print_health(args.base_url)
        if args.voices:
            return print_voices(args.base_url)
        if args.text:
            speed = args.speed if args.speed is not None else 1.0
            duration_factor = max(0.5, min(2.0, 1.0 / speed))
            return synth_once(args.base_url, args.voice, duration_factor,
                              args.out, use_cache=not args.fresh)
        if args.prewarm:
            return prewarm(args)
        return print_health(args.base_url)
    except (urllib.error.URLError, ValueError, OSError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
