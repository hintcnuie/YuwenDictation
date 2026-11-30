# EdgeTTS 预生成与童声音色（可选，离线播放）

| 项目 | 内容 |
|---|---|
| 目的 | 用 Microsoft EdgeTTS 生成更自然的中文童声，缓存到本机；听写运行时仍完全离线 |
| 默认 | 本机 Tingting（`say -v Tingting` + `[[pbas 48]]`） |
| 可选 | EdgeTTS 预生成；设置页提供“预热语音包”按钮 |
| 约束 | 只有用户点击“预热语音包”时才联网；**听写过程中不得调用 EdgeTTS** |

> 家庭局域网内另有自建 `tts-gateway`（Kokoro 童声），作为可选音源优先于 EdgeTTS；
> 不经过外网，未命中时自动回退到本文的 Edge/本机路径。详见
> [10 · 局域网 TTS 网关](10-局域网TTS网关.md)。

---

## 1. 音色 profile

设置页“语音 → 音色”提供三个 profile：

| profile | EdgeTTS 音色 | 特点 | 缓存键片段 |
|---|---|---|---|
| `xiaoyi`（默认） | `zh-CN-XiaoyiNeural` | 女童感、活泼（Cartoon / Lively） | `Edge-Xiaoyi` |
| `yunxia` | `zh-CN-YunxiaNeural` | 男童感、可爱（Cartoon / Cute） | `Edge-Yunxia` |
| `xiaoxiao` | `zh-CN-XiaoxiaoNeural` | 温柔女声（Warm），偏成人 | `Edge-Xiaoxiao` |

- Edge 免费端点只提供以上中文音色。Azure 专属童声
  `zh-CN-XiaoyouNeural` / `zh-CN-XiaoshuangNeural` 实测返回
  `NoAudioReceived`，因此不在设置页提供。
- 未预热的词条会自动回退本机 Tingting，不会因为缺音频而卡住听写。
- 运行时不切换音色：切换 profile 只是切换查找/预热的缓存键。

## 2. 缓存键（必须与 C++、脚本一致）

```text
EdgeTTS 缓存： fnv1a64("<词>|Edge-<Profile>|<rate>|<pitch>").wav
本地回退缓存： fnv1a64("<词>|TingtingLocal|<rate>|<pitch>").wav
```

- `<Profile>` 取值 `Xiaoyi` / `Yunxia` / `Xiaoxiao`。
- `<rate>`、`<pitch>` 是 App 设置里的语速（默认 145）与音高（默认 48），不是 EdgeTTS 的 `-10%` / `+0Hz`。
- 本地 `say` 回退永远写 `TingtingLocal` 键，因此“先试听、后预热”不会把本地音频误当成已下载童声，也不会让预热跳过该词。
- 旧版本使用 `<词>|Tingting|145|48`（本地与 Edge 共用）。升级后旧文件不再被读取；用设置页“清理语音缓存”可释放空间，或直接重新预热。

## 3. 安装

```bash
python3 -m venv .venv-edge
.venv-edge/bin/pip install edge-tts
# 需要 ffmpeg（本机已安装在 /usr/local/bin/ffmpeg 或 /opt/homebrew/bin/ffmpeg）
```

App 的“预热语音包”按钮按以下顺序查找 Python：

1. 环境变量 `YWD_EDGE_PYTHON`
2. 项目目录 `.venv-edge/bin/python`
3. 项目目录 `.venv/bin/python`
4. conda 环境 `YuwenDictation`（`~/miniconda3`、`~/anaconda3`、Homebrew Caskroom 等常见路径）
5. `/usr/local/bin/python3`、`/opt/homebrew/bin/python3`、`/usr/bin/python3`

如果使用 conda，环境名需与项目目录名一致：

```bash
conda create -n YuwenDictation python=3.12
conda run -n YuwenDictation pip install edge-tts
```

## 4. 在 App 里预热（推荐）

1. 打开“设置 → 语音”。
2. 选择音色（小艺 / 云夏 / 晓晓）。
3. 可选填写“代理”，例如 `http://127.0.0.1:9098`；留空则使用系统/环境代理。
4. 点击“预热语音包”并确认。

按钮会：

- 按当前音色、语速、音高计算缓存键；
- 为全部 220 个词条下载语音，已缓存的自动跳过；
- 显示 `i/n` 进度；可离开设置页，任务在后台继续；
- 完成后显示“已缓存 x/220”，并可在“试听语音”中立即对比；
- 预热失败时提示缺少 `edge-tts`、`ffmpeg` 或网络/代理问题。

> 这是 App 唯一的联网入口，且必须由用户点击触发。听写、复习、拍照评分均不联网。

## 5. 命令行预热（可选）

```bash
# 默认小艺，生成全部词条
.venv-edge/bin/python scripts/edge_tts_pregen.py --profile xiaoyi

# 男童云夏 + 代理
.venv-edge/bin/python scripts/edge_tts_pregen.py --profile yunxia \
  --proxy http://127.0.0.1:9098

# 只试第一单元前 5 个词；缓存到临时目录避免覆盖正式缓存
.venv-edge/bin/python scripts/edge_tts_pregen.py --profile xiaoyi \
  --unit 1 --limit 5 --cache /tmp/ywd-edge-cache

# 按自定义语速/音高生成缓存键（需与 App 设置一致）
.venv-edge/bin/python scripts/edge_tts_pregen.py --profile xiaoyi \
  --key-rate 160 --key-pitch 50

# 只打印目标，不联网
.venv-edge/bin/python scripts/edge_tts_pregen.py --profile xiaoyi --dry-run
```

常用参数：

| 参数 | 默认 | 说明 |
|---|---|---|
| `--profile` | `xiaoyi` | 音色 profile，见上表 |
| `--voice` | 由 profile 决定 | 覆盖 EdgeTTS 音色名 |
| `--key-voice` | 由 profile 决定 | 覆盖缓存键片段（高级） |
| `--rate` | `-10%` | EdgeTTS 合成语速 |
| `--pitch` | `+0Hz` | EdgeTTS 合成音高 |
| `--key-rate` | `145` | App 语速，参与缓存键 |
| `--key-pitch` | `48` | App 音高，参与缓存键 |
| `--proxy` | 空 | HTTP 代理，例如 `http://127.0.0.1:9098` |
| `--unit` / `--limit` | 无 | 限制预热范围 |
| `--cache` | App 数据目录 `tts/` | 输出目录 |
| `--force` | 关 | 覆盖已有 WAV |
| `--dry-run` | 关 | 只打印目标 |

脚本输出 `[i/n]` 与 `done: made=... skipped=... failed=...`，App 的预热进度即解析这些行。

## 6. 运行与回退

- 预热完成后直接听写；`TtsService.prepareWord` 命中 `Edge-<Profile>` 键就播放童声。
- 断网仍可播放；未预热/缓存损坏时回退本机 Tingting，并在本地键下缓存。
- 调整语速或音高会改变缓存键，需要重新预热才有童声；旧的童声缓存不会被删除。
- 关闭“使用预生成 EdgeTTS 语音包”后忽略 Edge 缓存，直接使用本机 Tingting。

## 7. 许可证与风险

- EdgeTTS 是非官方客户端，依赖 Microsoft 在线朗读服务；生成与分发前请确认服务条款。
- 不要把生成音频当作开源素材分发；家庭自用风险较低。
- 不使用商业游戏 OST/音效；BGM/SFX 使用项目内合成或 CC0。

## 8. 实测记录（2026-11-29）

```
zh-CN-XiaoyiNeural   +0Hz   F0 ≈ 302 Hz
zh-CN-XiaoxiaoNeural +0Hz   F0 ≈ 266 Hz
zh-CN-YunxiaNeural   +0Hz   F0 ≈ 292 Hz

可用：Xiaoyi / Yunxia / Xiaoxiao
不可用：XiaoyouNeural / XiaoshuangNeural（Edge 端点 NoAudioReceived）
```

建议：默认 `xiaoyi`（女童）或 `yunxia`（男童），`rate=-10%`、`pitch=+0Hz`；由孩子/家长试听后最终确定。
