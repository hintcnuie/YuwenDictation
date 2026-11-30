#!/usr/bin/env python3
"""Pre-generate Microsoft EdgeTTS audio into the app's offline WAV cache.

The C++ app never calls EdgeTTS while dictating. It looks up a WAV named
<fnv1a64(word|Edge-<Profile>|<rate>|<pitch>)>.wav in the app TTS cache and
plays it offline. This script fills that cache (network required once).

Setup (isolated environment):
    python3 -m venv .venv-edge
    .venv-edge/bin/pip install edge-tts
    # ffmpeg must be on PATH

Examples:
    .venv-edge/bin/python scripts/edge_tts_pregen.py --profile xiaoyi
    .venv-edge/bin/python scripts/edge_tts_pregen.py --profile yunxia
    .venv-edge/bin/python scripts/edge_tts_pregen.py --unit 1 --limit 5
    .venv-edge/bin/python scripts/edge_tts_pregen.py --profile xiaoxiao --proxy http://127.0.0.1:9098

Voice profiles (keep in sync with src/services/VoiceProfiles.h):
    xiaoyi   -> zh-CN-XiaoyiNeural    (female childlike, lively)
    yunxia   -> zh-CN-YunxiaNeural    (male child, cute)
    xiaoxiao -> zh-CN-XiaoxiaoNeural  (warm female)

Notes:
- Edge's free endpoint does not expose Azure-only child voices
  (zh-CN-XiaoyouNeural / zh-CN-XiaoshuangNeural); they return no audio.
- The app's local `say` fallback uses a separate <word>|TingtingLocal key, so
  a locally generated clip never blocks a later prewarm download.
- WAVs written by older versions under "<word>|Tingting|..." are no longer
  read by the app; run this script once to rebuild the cache, or use the
  "清理语音缓存" button afterwards.
- EdgeTTS is an unofficial client for Microsoft's online service. Review its
  terms and the generated-audio usage before redistribution.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

FNV_OFFSET = 1469598103934665603
FNV_PRIME = 1099511628211
MASK64 = (1 << 64) - 1

PROFILES = {
    "xiaoyi": {"voice": "zh-CN-XiaoyiNeural", "key": "Edge-Xiaoyi", "label": "小艺·女童"},
    "yunxia": {"voice": "zh-CN-YunxiaNeural", "key": "Edge-Yunxia", "label": "云夏·男童"},
    "xiaoxiao": {"voice": "zh-CN-XiaoxiaoNeural", "key": "Edge-Xiaoxiao", "label": "晓晓·温柔"},
}


def fnv1a64(text: str) -> str:
    h = FNV_OFFSET
    for byte in text.encode("utf-8"):
        h ^= byte
        h = (h * FNV_PRIME) & MASK64
    return f"{h:016x}"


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


async def synthesize(
    text: str, voice: str, rate: str, pitch: str, proxy: str | None, mp3_path: str
) -> None:
    import edge_tts  # imported lazily so --help works without the dependency

    communicate = edge_tts.Communicate(
        text, voice, rate=rate, pitch=pitch, proxy=proxy or None
    )
    await communicate.save(mp3_path)


def mp3_to_wav(mp3_path: str, wav_path: str) -> None:
    subprocess.run(
        [
            "ffmpeg",
            "-hide_banner",
            "-loglevel",
            "error",
            "-y",
            "-i",
            mp3_path,
            "-ar",
            "22050",
            "-ac",
            "1",
            wav_path,
        ],
        check=True,
    )


def main() -> int:
    parser = argparse.ArgumentParser(description="Pre-generate EdgeTTS WAVs for offline dictation")
    parser.add_argument("--data", default="data/小学语文词语表.json", help="word table JSON")
    parser.add_argument("--unit", type=int, default=None, help="only this unit (1-based)")
    parser.add_argument("--limit", type=int, default=None, help="max words")
    parser.add_argument(
        "--profile",
        default="xiaoyi",
        choices=sorted(PROFILES),
        help="voice profile; sets voice and cache-key segment",
    )
    parser.add_argument("--voice", default=None, help="override EdgeTTS voice name")
    parser.add_argument(
        "--key-voice",
        default=None,
        help="override the cache-key voice segment (advanced, must match the app)",
    )
    parser.add_argument("--rate", default="-10%", help="EdgeTTS rate, e.g. -10%%")
    parser.add_argument("--pitch", default="+0Hz", help="EdgeTTS pitch, e.g. +0Hz")
    parser.add_argument(
        "--key-rate",
        type=int,
        default=145,
        help="app speech-rate value in the cache key (default 145)",
    )
    parser.add_argument(
        "--key-pitch",
        type=int,
        default=48,
        help="app pitch value in the cache key (default 48)",
    )
    parser.add_argument(
        "--proxy",
        default=None,
        help="HTTP proxy for EdgeTTS, e.g. http://127.0.0.1:9098 (env proxies also work)",
    )
    parser.add_argument(
        "--cache",
        default=os.path.expanduser("~/Library/Application Support/YuwenDictation/tts"),
        help="app TTS cache directory",
    )
    parser.add_argument("--force", action="store_true", help="overwrite existing WAVs")
    parser.add_argument("--dry-run", action="store_true", help="print targets only")
    args = parser.parse_args()

    profile = PROFILES[args.profile]
    voice = args.voice or profile["voice"]
    key_voice = args.key_voice or profile["key"]

    data_path = Path(args.data)
    if not data_path.exists():
        print(f"word table not found: {data_path}", file=sys.stderr)
        return 2
    cache = Path(args.cache)
    cache.mkdir(parents=True, exist_ok=True)

    words = load_words(data_path, args.unit, args.limit)
    if not words:
        print("no words selected", file=sys.stderr)
        return 2

    print(
        f"profile={args.profile} ({profile['label']}) voice={voice} key={key_voice}",
        flush=True,
    )
    print(f"cache={cache}", flush=True)
    print(f"proxy={'on' if args.proxy else 'env/none'}", flush=True)
    print(f"words={len(words)}", flush=True)

    made = skipped = failed = 0
    for index, word in enumerate(words, 1):
        # Must match TtsService.edgeCacheKeyForWord:profile:rate:pitch:.
        key = fnv1a64(f"{word}|{key_voice}|{args.key_rate}|{args.key_pitch}")
        wav_path = cache / f"{key}.wav"
        if wav_path.exists() and not args.force:
            skipped += 1
            print(f"[{index}/{len(words)}] skip {word} -> {wav_path.name}", flush=True)
            continue
        print(f"[{index}/{len(words)}] {word} -> {wav_path.name}", flush=True)
        if args.dry_run:
            continue
        tmp_wav = wav_path.with_name(wav_path.stem + ".part.wav")
        mp3_path = ""
        try:
            with tempfile.NamedTemporaryFile(suffix=".mp3", delete=False) as tmp:
                mp3_path = tmp.name
            asyncio.run(
                synthesize(
                    f"{word}。", voice, args.rate, args.pitch, args.proxy, mp3_path
                )
            )
            mp3_to_wav(mp3_path, str(tmp_wav))
            # Atomic replace keeps a previous good clip if this download fails.
            os.replace(tmp_wav, wav_path)
            made += 1
        except Exception as exc:  # noqa: BLE001 - CLI should report and continue
            failed += 1
            print(f"  failed: {exc}", file=sys.stderr, flush=True)
        finally:
            for leftover in (mp3_path, str(tmp_wav)):
                if leftover:
                    try:
                        os.unlink(leftover)
                    except OSError:
                        pass

    print(f"done: made={made} skipped={skipped} failed={failed}", flush=True)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
