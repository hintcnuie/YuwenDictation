# EdgeTTS 预生成（可选，离线播放）

| 项目 | 内容 |
|---|---|
| 目的 | 用 EdgeTTS 生成更自然的中文儿童化语音，缓存到本机；听写运行时仍完全离线 |
| 默认 | 本机 Tingting（`say -v Tingting` + `[[pbas 48]]`） |
| 可选 | EdgeTTS 预生成；Beezee TTS 后续评估 |
| 约束 | EdgeTTS 生成时需要联网；**运行时不得调用 EdgeTTS** |

---

## 1. 为什么这样做

- 本机可用的离线中文音色是 Tingting；实测基频约 245 Hz，加 `[[pbas 48–50]]` 到 283–298 Hz。
- EdgeTTS 中文音色实测：
  - `zh-CN-XiaoyiNeural`（Cartoon/Lively）：+0Hz ≈ **302 Hz**，儿童感较强；
  - `zh-CN-XiaoxiaoNeural`（Warm）：+0Hz ≈ **266 Hz**，亲切但偏成人；
  - `zh-CN-YunxiaNeural`（Cute）：+0Hz ≈ **292 Hz**，偏男童/活泼。
- EdgeTTS 是**在线服务**，所以只用于“预生成 WAV”；C++ 听写时播放缓存，断网可用。

## 2. 安装

```bash
python3 -m venv .venv-edge
.venv-edge/bin/pip install edge-tts
# 需要 ffmpeg（本机已安装）
```

## 3. 生成到 App 离线缓存

C++ `TtsService` 的缓存键是：

```text
fnv1a64("<word>|Tingting|145|48") + ".wav"
```

脚本会按同样的键写入 `~/Library/Application Support/YuwenDictation/tts/`，所以 C++ 端无需修改。

```bash
# 先试 5 个词
.venv-edge/bin/python scripts/edge_tts_pregen.py --unit 1 --limit 5

# 第一单元全部
.venv-edge/bin/python scripts/edge_tts_pregen.py --unit 1

# 换成 Xiaoxiao 音色
.venv-edge/bin/python scripts/edge_tts_pregen.py --unit 1 --voice zh-CN-XiaoxiaoNeural --pitch +0Hz

# 只打印目标，不生成
.venv-edge/bin/python scripts/edge_tts_pregen.py --unit 1 --dry-run
```

> 注意：默认会覆盖同词条的本地 Tingting 缓存；想保留对比，用 `--cache /tmp/ywd-edge-cache` 先测试。

## 4. 运行

- 生成后直接启动 App；`TtsService.prepareWord` 命中 `<hash>.wav` 就播放 EdgeTTS 音频。
- 断网仍可播放；缓存缺失/损坏时回退本机 Tingting。
- 当前 App 没有“音色选择”UI；EdgeTTS 是“预生成替换缓存”的可选手段。后续可在设置页做 profile 选择。

## 5. 许可证与风险

- EdgeTTS 是非官方客户端，依赖 Microsoft 在线朗读服务；生成与分发前请确认服务条款。
- 不要把生成音频当作开源素材分发；家庭自用风险较低。
- 不使用商业游戏 OST/音效；BGM/SFX 使用项目内合成或 CC0。

## 6. 实测记录（2026-11-29）

```
zh-CN-XiaoyiNeural  +0Hz   F0 ≈ 302 Hz
zh-CN-XiaoxiaoNeural +0Hz  F0 ≈ 266 Hz
zh-CN-YunxiaNeural  +0Hz   F0 ≈ 292 Hz
```

建议首发儿童音色：`zh-CN-XiaoyiNeural`、`rate=-10%`、`pitch=+0Hz`；由孩子/家长试听后最终确定。
