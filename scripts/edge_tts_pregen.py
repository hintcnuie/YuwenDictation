#!/usr/bin/env python3
"""Pre-generate EdgeTTS audio into the app's offline WAV cache.

The C++ app never calls EdgeTTS at runtime. It looks up a WAV named
<fnv1a64(word|Tingting|145|48)>.wav in the app TTS cache and plays it offline.
This script fills that cache with EdgeTTS audio (network required once).

Setup (isolated environment):
    python3 -m venv .venv-edge
    .venv-edge/bin/pip install edge-tts
    # ffmpeg must be on PATH

Examples:
    .venv-edge/bin/python scripts/edge_tts_pregen.py --unit 1
    .venv-edge/bin/python scripts/edge_tts_pregen.py --unit 1 --limit 5
    .venv-edge/bin/python scripts/edge_tts_pregen.py --voice zh-CN-XiaoxiaoNeural --pitch +0Hz

Notes:
- Default voice: zh-CN-XiaoyiNeural (childlike). Measured ~302 Hz at +0Hz/-10%.
- This overwrites the local Tingting cache for the selected words; use --cache to test.
- EdgeTTS is an unofficial client for Microsoft's online service. Review its terms
  and the generated-audio usage before redistribution.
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


async def synthesize(text: str, voice: str, rate: str, pitch: str, mp3_path: str) -> None:
    import edge_tts  # imported lazily so --help works without the dependency

    communicate = edge_tts.Communicate(text, voice, rate=rate, pitch=pitch)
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
    parser.add_argument("--voice", default="zh-CN-XiaoyiNeural", help="EdgeTTS voice")
    parser.add_argument("--rate", default="-10%", help="EdgeTTS rate, e.g. -10%%")
    parser.add_argument("--pitch", default="+0Hz", help="EdgeTTS pitch, e.g. +0Hz")
    parser.add_argument(
        "--cache",
        default=os.path.expanduser("~/Library/Application Support/YuwenDictation/tts"),
        help="app TTS cache directory",
    )
    parser.add_argument("--force", action="store_true", help="overwrite existing WAVs")
    parser.add_argument("--dry-run", action="store_true", help="print targets only")
    args = parser.parse_args()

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

    print(f"voice={args.voice} rate={args.rate} pitch={args.pitch}")
    print(f"cache={cache}")
    print(f"words={len(words)}")

    made = skipped = failed = 0
    for index, word in enumerate(words, 1):
        # Must match TtsService.mm: FNV1a64 of "<word>|Tingting|145|48".
        key = fnv1a64(f"{word}|Tingting|145|48")
        wav_path = cache / f"{key}.wav"
        if wav_path.exists() and not args.force:
            skipped += 1
            print(f"[{index}/{len(words)}] skip {word} -> {wav_path.name}")
            continue
        print(f"[{index}/{len(words)}] {word} -> {wav_path.name}")
        if args.dry_run:
            continue
        try:
            with tempfile.NamedTemporaryFile(suffix=".mp3", delete=False) as tmp:
                mp3_path = tmp.name
            asyncio.run(
                synthesize(f"{word}。", args.voice, args.rate, args.pitch, mp3_path)
            )
            mp3_to_wav(mp3_path, str(wav_path))
            os.unlink(mp3_path)
            made += 1
        except Exception as exc:  # noqa: BLE001 - CLI should report and continue
            failed += 1
            print(f"  failed: {exc}", file=sys.stderr)

    print(f"done: made={made} skipped={skipped} failed={failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
