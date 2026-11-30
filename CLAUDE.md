# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

YuwenDictation（汉字探险）is a macOS dictation game for a primary-school child using 人教版四年级上册. The app is C++20 + Objective-C++ + AppKit; there is no Qt, OpenCV, or llama.cpp dependency. It makes no external/cloud/telemetry network calls at runtime. Two optional voice sources are user-triggered: the EdgeTTS prewarm button (internet, caches WAVs) and the LAN `tts-gateway` (home LAN only, disabled by default in settings, falls back to Edge/local when unreachable).

The “运行” button in the task briefing is **only a start-dictation button**. It does not compile or execute the displayed C++ array.

## Commands

```bash
# Configure / build / run (presets use Unix Makefiles)
cmake --preset macos-debug
cmake --build --preset macos-debug
open build/macos-debug/yuwen_dictation.app

# Release
cmake --preset macos-release
cmake --build --preset macos-release

# Tests
ctest --test-dir build/macos-debug --output-on-failure
ctest --test-dir build/macos-debug -R core_tests --output-on-failure
ctest --test-dir build/macos-debug -R self_test --output-on-failure

# Portable core only (same path as Windows CI; no AppKit/ObjC++)
cmake -S . -B build/core-only -DYWD_CORE_ONLY=ON -DCMAKE_BUILD_TYPE=Debug
cmake --build build/core-only
ctest --test-dir build/core-only --output-on-failure
```

CI: `.github/workflows/windows-core.yml` runs the `windows-core` preset on `windows-2022`; `.github/workflows/macos.yml` builds the app and runs core_tests + ui-smoke on `macos-latest`.

```bash

# Direct self-test / UI smoke (same entry points as the app flags)
./build/macos-debug/ywd_self_test
./build/macos-debug/yuwen_dictation.app/Contents/MacOS/yuwen_dictation --self-test
./build/macos-debug/yuwen_dictation.app/Contents/MacOS/yuwen_dictation --ui-smoke
```

There is no lint target. Core builds with `-Wall -Wextra -Wpedantic`; Objective-C++ targets use `-Wall -Wextra` and ARC. Tests use the `build/macos-debug` preset; a plain `build/` directory also exists in some sessions, so use the directory you configured.

Optional EdgeTTS pre-generation (network once, offline playback afterwards):

```bash
python3 -m venv .venv-edge
.venv-edge/bin/pip install edge-tts
.venv-edge/bin/python scripts/edge_tts_pregen.py --profile xiaoyi --unit 1 --limit 5
.venv-edge/bin/python scripts/edge_tts_pregen.py --profile yunxia --proxy http://127.0.0.1:9098
```

`ffmpeg` must be on `PATH`. The script writes WAVs to `~/Library/Application Support/YuwenDictation/tts/`. Voice profiles: `xiaoyi` (XiaoyiNeural, female child), `yunxia` (YunxiaNeural, male child), `xiaoxiao` (XiaoxiaoNeural). Azure-only child voices (XiaoyouNeural/XiaoshuangNeural) are not available on the Edge endpoint.

Optional LAN TTS gateway (stdlib-only probe/prewarm; see `docs/10-局域网TTS网关.md`):

```bash
python3 scripts/tts_gateway_probe.py --health
python3 scripts/tts_gateway_probe.py --voices
python3 scripts/tts_gateway_probe.py --text 奇观 --out /tmp/qiguan.wav
python3 scripts/tts_gateway_probe.py --prewarm --voice girl_real --unit 1 --limit 5
YWD_TTS_GATEWAY_URL=http://192.168.50.249:8080 ./build/macos-debug/ywd_self_test
```

Stop the GUI app after manual/UI runs (`pkill -f yuwen_dictation`) so the next launch is clean.

## Architecture

### Layers

- `src/core/` — pure C++20, no AppKit. Models and all testable rules:
  - `Models.h`: `WordBook`, `Unit`, `Section`, `WordMeta`, `GameProfile`, `WordStat`.
  - `MatchEngine`: UTF-8-aware Levenshtein, normalization, OCR-line-to-word DP alignment, combo calculation.
  - `ScoreRules`: stars/XP/coins/combo.
  - `Leitner`: box intervals (1/3/7 days) and review scheduling.
  - `DateUtil`: local day number and ISO date.
- `src/services/` — Objective-C++ wrappers around platform APIs:
  - `WordBookLoader`, `ProgressStore`, `SettingsStore`, `TtsService`, `AudioService`, `CameraService`, `PhotoService`, `VisionOcrService`, `PdfSheetService`, `PinyinService`, `AppPaths`.
- `src/ui/MainViewController.mm` — the AppKit application shell and state machine. It programmatically builds every page, owns `WordBook`/`GameProfile`/settings, runs dictation timers, and coordinates services. There are no XIB/storyboard files.
- `src/AppDelegate.mm`, `src/main.mm` — window/menu setup and `--self-test` / `--ui-smoke` entry points.
- `tests/core_tests.cpp` — pure C++ CTest unit tests.
- `src/SelfTest.mm` — Objective-C++ integration/self-tests (data, TTS, camera, PDF, Vision OCR, settings).

### Main data flow

```text
data/*.json -> WordBookLoader -> WordBook
WordBook -> MainViewController map/briefing/dictation
MainViewController -> TtsService (LAN gateway / EdgeTTS / Tingting WAV cache) + PinyinService (offline pinyin)
Camera/import -> VisionOcrService -> alignWords -> parent confirmation rows
confirmed rows -> ScoreRules + Leitner -> GameProfile -> ProgressStore (progress.json)
SettingsStore (settings.json) -> TtsService/AudioService/MainViewController
PdfSheetService -> A4 PDF (printed manually via Preview)
```

Important state:
- A level ID is `"<unit>.<sectionIndex>"` (for example `"1-0"`, section index is 0-based, not lesson number). Reviews use `"review"`.
- `Section.words` and `Section.metas` are parallel vectors of the same length.
- `_photoRows` (in `MainViewController`) is the source of truth for the confirmation screen; the segmented controls only update row status.
- Photo OCR runs on a background queue and returns to the main queue. Every callback checks that `_photoPage` is still the current page before touching UI.
- Dictation uses `_secondPlayTimer`, `_thirdPlayTimer`, and `_advanceTimer`; always go through `cancelDictationTimers` / `stopDictation` when leaving a page.
- The settings page and header toggles mutate the same `AppSettings` object; `applySettings` must keep TTS, audio, header checkboxes, and settings controls in sync.

### Resource and bundle behavior

- CMake post-build copies `data/`, `assets/`, `images/`, and `scripts/` into `Contents/Resources/`.
- `AppPaths` resolves resources from the app bundle first, then falls back to `YWD_SOURCE_DIR` for non-bundle/self-test execution. If you add a resource directory, update both `AppPaths` (if needed) and the CMake `copy_directory` block.
- `images/logo.png` is the mascot asset used by `MascotButton`; keep it committed and bundled.
- Runtime user data lives under `~/Library/Application Support/YuwenDictation/`:
  - `progress.json`, `settings.json`, `tts/`, `photos/`, `print/`.
- Photos are retained by default; deletion is manual (photo page or settings). Do not add automatic cleanup.

## Cross-file invariants

- **Matching thresholds**: in `alignWords`, OCR confidence below `0.2` is `Unclear`, exact normalized text is `Correct`, similarity at least `0.4` is `Wrong`, otherwise `Unclear`. DP gap penalty is `-0.15`, minimum match score is `0.35`. Changing these requires updating `tests/core_tests.cpp` and `src/SelfTest.mm`.
- **Photo orientation**: `PhotoService` must run after every camera capture (before preview/OCR). It uses Vision on 0/90/180/270° thumbnails, scores readable text plus header-at-top/footer-at-bottom placement, and physically rotates the full JPEG. ffmpeg/Continuity Camera frames carry no orientation metadata, so EXIF alone is not enough. The photo page's manual “旋转照片” is the fallback. `VisionOcrService` also applies EXIF orientation for imported images.
- **OCR header filtering**: `VisionOcrService` merges same-line observations and drops normalized header lines longer than 24 bytes or containing words such as `听写纸`, `汉字探险`, `姓名`, `日期`, `关卡`, `能量`. The A4 sheet’s header fields and row layout are coupled to this filter; verify OCR self-tests when changing the sheet.
- **TTS cache key**: EdgeTTS clips use FNV-1a64 of `"<word>|Edge-<Xiaoyi|Yunxia|Xiaoxiao>|<rate>|<pitch>"`; LAN gateway clips use `"<word>|Gateway-<voice>|<rate>|<pitch>"`; local `say` fallbacks always use `"<word>|TingtingLocal|<rate>|<pitch>"`. `scripts/edge_tts_pregen.py` and `scripts/tts_gateway_probe.py` must generate the same keys (`--profile`/`--voice`, `--key-rate`, `--key-pitch`), and `src/services/VoiceProfiles.h` is the single source for profile names/voice names/key segments. `SettingsStore` changes rate/pitch; the key changes accordingly. Disabling the pre-generated Edge cache makes `TtsService` ignore Edge keys but still reuse local clips. The old `<word>|Tingting|145|48` keys are legacy and no longer read.
- **LAN gateway**: disabled by default (`lanTtsEnabled=false`). When enabled, `prepareWord` order is gateway cache → live `POST /tts` (LAN, 12 s timeout, 60 s circuit breaker) → Edge cache → local `say`. The gateway runs **IndexTTS-2.5** (2026-11-30); valid voices are `GET /voices` (`girl_real`, `boy_hero`, `girl_jie`, `hero_boy`, `news_f`, `villain_m`), default `girl_real`. Old Kokoro IDs (`girl_9y`, `boy_8y`, ...) return 404 and must not be reintroduced. IndexTTS worker now computes `eff_df = clamp(duration_factor / speed, 0.5, 2.0)` (speed fix 2026-11-30). The app still sends `speed=1.0` + `duration_factor = clamp(145/rate, 0.5, 2.0)` so it works with both the old and new worker. Pitch is unsupported. `resources/Info.plist` allows local networking only (`NSAllowsLocalNetworking`); do not add `NSAllowsArbitraryLoads`.
- **Data assumptions**: tests assert 5 units, 21 sections, 220 words. `WordBookLoader` accepts words as strings or objects and accepts `lesson_num` or `lesson_no`. Metadata is looked up by word.
- **Settings bounds**: `AppSettings::clampToValidRange` is the single source of truth for speech rate (100–220), pitch (30–80), repeats (1–3), wait (3–15s), and volumes (0–1). Store load/save must clamp; UI sliders should use the same ranges.
- **Briefing code**: `src/core/BriefingCode.cpp` is the single source for the C++ snippet shown on the task briefing page. It must keep `using namespace std;`, avoid every `std::` prefix and `vector`, and use a plain `string words[]` array (primary-school readability). `tests/core_tests.cpp` enforces these rules; `docs/01` examples must match.
- **PDF layout**: `PdfSheetService` draws A4 595×842, with the title/subtitle, 姓名/班级/课时 line, instructions, up to 15 rows at 41pt spacing, and footer. If you move rows, re-check the OCR header filter and print preview.
- **Offline/child safety**: no implicit external network requests. Internet access happens only through the settings “预热 EdgeTTS 语音包” button (and the manual script), both explicit/confirmed. The LAN gateway is the only runtime network path: it is off by default, user-enabled, restricted to the home LAN, and must always fall back to Edge/local. No ads/IAP/loot boxes/online rankings/telemetry; encourage without shaming; do not copy commercial game names, assets, or audio. Record any new media license in `assets/CREDITS.md`.

## Testing layers

- `core_tests` exercises pure C++ rules (normalization, edit distance, alignment/noise, scoring, Leitner).
- `self_test` exercises ObjC++ integration: data counts/metadata, TTS generation, TTS cache keys/profile selection (Edge + LAN gateway), camera enumeration, PDF generation, synthetic print/handwriting OCR, pinyin (`奇观 -> qí guān`), logo loading, settings defaults/round-trip/clamping/corrupt fallback, voice profile/proxy/LAN-gateway persistence. Set `YWD_TTS_GATEWAY_URL` to add 3 live LAN checks; without it the gateway checks stay offline.
- `--ui-smoke` builds map, briefing, photo/manual, errors, settings, and map pages without needing a human.
- There is no coverage tool configured. Every change must append date, commit SHA, change summary, and test-count change to `docs/测试记录与覆盖率.md`.

## Collaboration workflow

This is a private repo tracked with GitHub Issues + Projects. Do not start a change without an Issue.

- Branch: `feat/<issue#>-slug`, `fix/<issue#>-slug`, `spike/<issue#>-slug`, `docs/<issue#>-slug`, `chore/<issue#>-slug`.
- Commit: `type(scope): summary (#issue)`.
- PR/commit must reference the issue. Because tasks require human review, use `Refs #<issue>` rather than `Closes #<issue>` so merging does not auto-close a task.
- Move the issue to `In Progress` when starting, then `In Review` + `Human Review = Pending` when the PR is ready. Only a human reviewer may set `Human Review = Approved` and move it to `Done`.
- Board: https://github.com/hintcnuie/projects/2 (Kanban `Group by → Status`; `Human Review Queue` filters In Review).
- Update `docs/测试记录与覆盖率.md` in the same work; ensure the PR checklist covers offline behavior, child safety, and asset licensing.

## Before changing the photo pipeline

Read `docs/06-MVP1-实现说明.md` first. Current implementation is Apple Vision OCR + DP alignment + parent confirmation; Qwen3-VL and ArUco are not integrated. Do not present the Vision baseline as model-based handwriting recognition. Low-confidence results intentionally remain `待确认` and require parent confirmation.
