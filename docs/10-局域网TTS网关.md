# 10 · 局域网 TTS 网关（可选语音源）

| 项目 | 内容 |
|---|---|
| 目的 | 复用家庭局域网内已部署的 [tts-gateway](https://github.com/hintcnuie/tts-gateway)，获得比 `say -v Tingting` 更自然的童声 |
| 服务地址 | `http://192.168.50.249:8080`（DHCP 分配，路由器重启后可能变化） |
| 默认 | **关闭**；在“设置 → 本地（局域网内部）语音服务”中勾选后生效 |
| 约束 | 只访问家庭局域网内自建服务，不经过外网；连不上时自动回退 EdgeTTS 缓存 / 本机 Tingting |
| 运行时 | 启用后，`TtsService.prepareWord` 优先查网关缓存，未命中时在局域网内实时合成 |

## 1. 服务接口（2026-11-30 晚间实测）

> **服务已更新**：网关从 Kokoro 切换为 **IndexTTS-2.5（CUDA，bf16）**。
> 旧的 Kokoro 逻辑音色（`girl_9y`、`boy_8y`、`narrator_f` 等）现在返回 404；
> App 已改为 `girl_real` / `boy_hero` / `girl_jie` 等新音色。历史诊断见 §6。

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/health` | `ok`、引擎可用性、音色数 |
| GET | `/voices` | 逻辑音色列表（`id`、`engine`、`engine_voice`、`enabled`） |
| POST | `/tts` | 合成 WAV（`audio/wav`，24 kHz 单声道 16-bit PCM） |
| POST | `/v1/audio/speech` | OpenAI 兼容入口，参数同上 |
| POST | `/tts/batch` | 异步批量任务，返回 `task_id` |
| GET | `/tts/batch/{task_id}` | 进度（`status`、`done`、`percent`、`failed`） |
| GET | `/tts/batch/{task_id}/download` | ZIP（`NNNN_<id>.wav` + `manifest.json`） |

### 1.1 健康检查

```bash
curl -s http://192.168.50.249:8080/health
```

实测返回：

```json
{"ok":true,"uptime_s":6113.5,"host":"0.0.0.0","port":8080,
 "engines":{"mock":{"available":true},
            "indextts":{"available":true,"engine":"indextts","version":"2.5",
                        "device":"cuda","bf16":true}},
 "voices":7}
```

当前没有 Kokoro 引擎；IndexTTS worker 已在 `127.0.0.1:7860` 运行。

### 1.2 音色

```bash
curl -s http://192.168.50.249:8080/voices
```

当前可用音色（全部 IndexTTS，`enabled=true`；`mock_tone` 除外）：

| id | engine_voice | App 显示名 | 说明 |
|---|---|---|---|
| `girl_real` | `girl_real.wav` | 小真·真人女童 | 真人小女孩童声，语气稳；App 默认 |
| `boy_hero` | `boy_hero.wav` | 小勇·真人男童 | 真人小男孩童声，正义感强，短句有力 |
| `girl_jie` | `girl_jie.wav` | 小姐姐·真人女童 | 真人“小孩姐”童声，更俏、语速偏快 |
| `hero_boy` | `hero_boy.wav` | 主角男童（实验） | 克隆自合成种子，音色偏电，建议与 boy_hero 对比 |
| `news_f` | `news_f.wav` | 新闻女声 | 真人新闻主播女声，播报腔，适合科普旁白 |
| `villain_m` | `villain_m.wav` | 低沉男声 | 真人男声，纪录片旁白，低沉阴森 |

`mock_tone` 是测试音（非真实语音），不放进 App 设置。旧的 Kokoro 音色 ID 已全部失效（404）。

### 1.3 单条合成

```bash
curl -s -X POST http://192.168.50.249:8080/tts \
  -H 'Content-Type: application/json' \
  -d '{"text":"你好，汉字探险","voice":"girl_real","speed":1.0,"lang":"ZH","cache":true}' \
  -o /tmp/tts.wav
```

请求字段：

| 字段 | 默认 | 说明 |
|---|---|---|
| `text` | 必填 | 要合成的文本 |
| `voice` | `boy_hero` | 逻辑音色 id（App 默认 `girl_real`） |
| `speed` | `1.0` | 0.5–2.0；worker 内部按 `eff_df = duration_factor / speed` 处理 |
| `duration_factor` | `1.0` | 仅 IndexTTS；>1 变慢；与 speed 共同决定实际时长因子 |
| `emotion` | 无 | 仅 IndexTTS |
| `lang` | `ZH` | 语言 |
| `cache` | `true` | 服务端缓存 |

响应头：`x-engine`、`x-voice`、`x-duration`、`x-cached`（0/1）。IndexTTS 短词首次约 **2.5 秒**（GPU），命中服务端缓存约 **0.12 秒**。

### 1.4 OpenAI 兼容入口

```bash
curl -s -X POST http://192.168.50.249:8080/v1/audio/speech \
  -H 'Content-Type: application/json' \
  -d '{"input":"听写开始","voice":"girl_real","response_format":"wav"}' \
  -o /tmp/tts-openai.wav
```

### 1.5 批量合成

```bash
curl -s -X POST http://192.168.50.249:8080/tts/batch \
  -H 'Content-Type: application/json' \
  -d '{"items":[{"id":"a","text":"奇观。","voice":"girl_real"},
                {"id":"b","text":"农历。","voice":"boy_hero"}]}'
# {"task_id":"...","status":"queued","total":2,...}

curl -s http://192.168.50.249:8080/tts/batch/<task_id>
curl -s -o batch.zip http://192.168.50.249:8080/tts/batch/<task_id>/download
```

ZIP 内为 `0000_<id>.wav` 等文件与 `manifest.json`（含 `id → file`、时长、是否缓存命中）。App 目前按词逐条预热（进度更细、可随时中断）；批量接口保留给后续优化。

## 2. App 集成

### 2.1 音源优先级

启用局域网网关后，`TtsService.prepareWord` 的查找顺序：

```text
Gateway-<voice> 缓存 → 局域网实时合成 → Edge-<Profile> 缓存 → 本机 Tingting
```

- 网关未命中时实时 `POST /tts`，成功后原子写入缓存；失败后 60 秒内不再尝试（熔断），直接走 Edge/本地。
- 网关关闭时行为与旧版本一致（Edge → Tingting）。
- 听写开始前仍会后台预取当前关卡全部词条，因此网关可用时首词延迟主要发生在“正在准备语音…”阶段。

### 2.2 缓存键

```text
网关：    FNV64("<词>|Gateway-<voice>|<rate>|<pitch>").wav
EdgeTTS： FNV64("<词>|Edge-<Xiaoyi|Yunxia|Xiaoxiao>|<rate>|<pitch>").wav
本地回退：FNV64("<词>|TingtingLocal|<rate>|<pitch>").wav
```

与 `scripts/tts_gateway_probe.py` 完全一致（参数 `--voice`、`--key-rate`、`--key-pitch`）。
IndexTTS worker 现在支持 `speed`，内部按 `eff_df = duration_factor / speed` 计算（2026-11-30 晚修复）。App 为兼容旧/新 worker 仍发送 `speed=1.0` + `duration_factor = clamp(145 / rate, 0.5, 2.0)`（rate 113→1.28 更慢，145→1.00，220→0.66 更快）；两种写法实测等价（`speed=1.0/df=1.283` 与 `speed=0.779/df=1.0` 均为 1.637s）。音高不支持（worker 没有 pitch 参数），但音高仍参与缓存键以与 App 其它音源保持一致。

### 2.3 设置项（`settings.json`）

| 键 | 默认 | 说明 |
|---|---|---|
| `lanTtsEnabled` | `false` | 启用局域网网关 |
| `lanTtsBaseURL` | `http://192.168.50.249:8080` | 网关地址；保存时裁剪空白与末尾 `/` |
| `lanTtsVoice` | `girl_real` | 网关音色 id；空值归一化为 `girl_real` |

设置页“本地（局域网内部）语音服务”卡片提供：启用开关、地址、`检测服务`（GET `/health` + `/voices`）、`试听语音`、音色下拉、`预热局域网语音包`、状态行。`试听语音` 用当前网关音色合成并播放“奇观”，即使网关未启用也可单独试听；音色/地址未保存时先按输入框内容生效。预热会为 220 个词条逐条请求，已缓存自动跳过，显示 `i/n` 失败数。

### 2.4 App Transport Security

`resources/Info.plist` 增加：

```xml
<key>NSAppTransportSecurity</key>
<dict>
    <key>NSAllowsLocalNetworking</key>
    <true/>
</dict>
```

仅放开本地网络明文 HTTP；不启用 `NSAllowsArbitraryLoads`。实测 App Bundle 的 `--self-test` 可直接访问 `http://192.168.50.249:8080`。

## 3. 调试脚本

`scripts/tts_gateway_probe.py` 只依赖 Python 标准库（无需 edge-tts/ffmpeg）：

```bash
# 健康检查 / 音色
python3 scripts/tts_gateway_probe.py --health
python3 scripts/tts_gateway_probe.py --voices

# 单条试听
python3 scripts/tts_gateway_probe.py --text 奇观 --out /tmp/qiguan.wav

# 预热全部词条到 App 缓存（默认 girl_real / rate 145 / pitch 48）
python3 scripts/tts_gateway_probe.py --prewarm --voice girl_real

# 只试第一单元前 5 个词，输出到临时目录
python3 scripts/tts_gateway_probe.py --prewarm --unit 1 --limit 5 \
  --cache /tmp/ywd-gateway-cache

# 指定地址（或环境变量 TTS_GATEWAY_URL）
TTS_GATEWAY_URL=http://192.168.50.249:8080 python3 scripts/tts_gateway_probe.py --health

# 只打印目标，不联网
python3 scripts/tts_gateway_probe.py --prewarm --dry-run
```

常用参数：

| 参数 | 默认 | 说明 |
|---|---|---|
| `--base-url` | `http://192.168.50.249:8080` | 网关地址 |
| `--voice` | `girl_real` | 网关音色 id |
| `--text` / `--out` | 无 / `/tmp/tts-gateway-probe.wav` | 单条合成 |
| `--prewarm` | 关 | 按词语表预热缓存 |
| `--data` | `data/小学语文词语表.json` | 词语表 |
| `--unit` / `--limit` | 无 | 限制预热范围 |
| `--key-rate` / `--key-pitch` | `145` / `48` | App 缓存键参数 |
| `--speed` | `key-rate/145` | 覆盖网关合成语速 |
| `--cache` | App 数据目录 `tts/` | 输出目录 |
| `--force` | 关 | 覆盖已有 WAV |
| `--fresh` | 关 | 绕过网关服务端缓存（`cache=false`）；worker/模型更新后用它重新预热 |
| `--dry-run` | 关 | 只打印目标 |

## 4. 测试记录（2026-11-30）

### 4.0 上午（Kokoro 时期，历史）

- `GET /health`：`ok=true`，kokoro 可用，`voices=11`。
- `GET /voices`：9 个 `enabled`（8 个 Kokoro + mock_tone），2 个 IndexTTS 关闭。
- `POST /tts`（girl_9y / 「你好，汉字探险」）：200，`audio/wav`，24 kHz/16-bit/单声道，128444 字节，首次 4.6 秒。
- 重复请求：`x-cached: 1`，耗时 0.093 秒。
- `POST /v1/audio/speech`（boy_8y）：200，WAV 正常。
- `POST /tts/batch`（3 条）：约 5.4 秒完成，ZIP 含 3 个 WAV + manifest。
- App `--self-test`（`YWD_TTS_GATEWAY_URL=http://192.168.50.249:8080`）：健康探测 + 合成 + WAV 大小检查通过；普通 `--self-test` 跳过联网检查。
- `scripts/tts_gateway_probe.py --prewarm --unit 1 --limit 3`：3/3 成功，缓存键与 C++ 一致（`奇观 → bb1c78807ef0e3e7.wav`）。
- 全量预热（boy_8y，rate 145 / pitch 48）：220/220 成功、0 失败，单条约 0.3–0.4 秒；`afinfo` 验证产物为 24000 Hz / Int16 / 单声道 WAV，可被 `AVAudioPlayer` 播放。

### 4.1 晚间更新：IndexTTS-2.5 上线（当前状态）

- `GET /health`：`indextts.available=true`，`version=2.5`，`device=cuda`，`bf16=true`；引擎仅 `indextts` + `mock`，Kokoro 已移除；`voices=7`。
- `GET /voices`：6 个 IndexTTS 音色（`girl_real`、`boy_hero`、`girl_jie`、`hero_boy`、`news_f`、`villain_m`）+ `mock_tone`，全部 enabled。
- `POST /tts`（`speed=0.78`，文本「奇观。」）：全部 6 个音色返回 200、24 kHz/16-bit/单声道 WAV；时长 1.12–1.79 秒。
  - `girl_real` 1.347 s / 64688 B；`boy_hero` 1.428 s / 68590 B；`girl_jie` 1.428 s；`news_f` 1.474 s；`villain_m` 1.788 s；`hero_boy` 1.115 s。
- 单条首次约 2.5 秒（GPU），服务端缓存命中约 0.12 秒（`x-cached: 1`）。
- **worker `speed` 已修复（2026-11-30 晚）**：`worker/indextts_worker.py` 现在计算 `eff_df = clamp(duration_factor / speed, 0.5, 2.0)`，并回传 `X-Speed` / `X-Duration-Factor`。实测同一文本「奇观。」（`cache=false`）：`speed=0.5` → 3.030s，`speed=1.0` → 1.44s（1.31–1.67），`speed=2.0` → 0.76s；`speed=1.0/df=1.283` 与 `speed=0.779/df=1.0` 均值 1.71–1.82s。App 继续发送 `speed=1.0` + `df=145/rate`，兼容旧/新 worker。
- **服务端缓存未随 worker 版本失效**：`cache=true` 可能命中旧 worker 生成的音频（本轮 `cache=false` 重新合成与缓存样本存在差异）。App 预热改用 `--fresh` 绕过；网关侧建议加 `CACHE_VERSION`/worker hash 或更新后清空 `cache/`（#151）。
- 旧 Kokoro ID `girl_9y` 返回 **404**；App 已切换到新 IndexTTS 音色，默认 `girl_real`。
- App 真实网关自测：健康探测 + `girl_real` 合成 + WAV 大小检查通过（详见测试记录）。
- 全量预热（`--fresh`，girl_real，rate 113/pitch 37）：220/220 成功、0 失败，平均 2.15s/词。

## 5. 限制与注意

- 网关是 DHCP 地址；IP 变化后需在设置页更新地址，或为 Windows 主机配置路由器静态租约。
- 语速：worker 支持 `speed` 与 `duration_factor`（eff=df/speed）；App 固定 `speed=1.0` + `df=145/rate`，兼容旧/新 worker。音高不支持，调音高只会改变缓存键，不会改变网关音频。
- 网关关闭或断网时回退 EdgeTTS/本机 Tingting；连续失败后熔断 60 秒。
- `试听语音` 只走网关：失败时提示错误而不回退 Edge/本机，避免听到的音色与标签不符。
- IndexTTS 已启动（CUDA）；旧 Kokoro 缓存文件（`Gateway-boy_8y` 等）不再被读取，可手动清理。
- 网关服务端缓存目前不带 worker 版本；更新 worker/模型后请用 `--prewarm --fresh` 重新预热，或清空网关 `cache/`（#151）。
- 旧设置中的 Kokoro 音色 ID 会自动迁移：`girl_*`→`girl_real`，`boy_*`→`boy_hero`，`narrator_f`/`teacher_f`→`news_f`，`narrator_m`→`villain_m`，无需手改 JSON。
- IndexTTS 短词合成约 2–3 秒/词；建议先在设置页预热，再让孩子听写。
- 音频仅在本机与家庭局域网内传输，不经过外网；服务端缓存位于 Windows 主机 `tts-gateway/out/`。

## 6. 音质诊断与调优（Kokoro 时期，2026-11-30 白天）

> **历史记录**：本节诊断的是白天 Kokoro 快线状态。晚间 IndexTTS-2.5 已上线（见 §4.1），6.2 的根因已解除；保留作为调优与网关修正的历史依据。§6.3 的编号音色问题仅适用于 Kokoro v1.1-zh，当前服务已不再提供 Kokoro。

### 6.1 App 调用是否符合接口

符合。App 使用 `POST /tts`，字段为 `text`（词语 + 句号）、`voice`（`GET /voices` 返回的逻辑音色 ID）、`speed = rate/145`（145 时为 1.0）、`lang=ZH`、`cache=true`；服务返回 200 与合法 24 kHz/16-bit/单声道 WAV（RIFF/WAVE 头校验通过），没看到削波：

| 样本 | 采样率 | 时长 | 峰值 | RMS |
|---|---|---|---|---|
| 网关 `boy_8y`「奇观」 | 24 kHz | 1.50 s | 0.500 | 0.050 |
| EdgeTTS `yunxia`「奇观」 | 22.05 kHz | 1.87 s | 0.654 | 0.064 |

因此问题不在调用参数、播放音量或缓存格式，而在网关当前的引擎与音色选择。

### 6.2 根因：走的是 Kokoro「快线」，不是精品线

网关自己的 `docs/project-summary.md` 写明：

- **快线 Kokoro-82M**：CPU、快、免费；没有情绪/克隆，音质上限受 82M 小模型限制。
- **精品线 IndexTTS-2.5**：GPU、克隆、情绪、`duration_factor`；需要独立 worker（`127.0.0.1:7860`）。

当前 `/health` 返回 `indextts.available=false`（worker 未启动），所以所有请求都只能落到 Kokoro。孩子听到的“音质不好”主要是这个原因，不是 App 调错了接口。

另外，`voices.yaml` 里的具名音色（`girl_9y`、`boy_8y` 等）映射到 **Kokoro-82M v1.0**；只有编号音色（`zf_001` 这类）才会自动切到中文优化版 **Kokoro-82M-v1.1-zh**。App 默认使用具名音色，因此没有用上 v1.1-zh。

### 6.3 发现的网关/文档问题（可在另一台机器修正）

1. **编号音色数量与命名范围写错**：README/`project-summary.md` 说 v1.1-zh 有“103 个编号音色”，`zf_001`~`zf_0xx`、`zm_0xx`；实际 HuggingFace 仓库有 103 个文件，其中 100 个中文音色，但 ID 是**稀疏**的，不存在 `zf_010`、`zf_020`、`zm_001`。
   - 实测 `zf_001` 返回 200；`zf_010` / `zf_020` / `zm_001` 返回 503，原因是 `RemoteEntryNotFoundError`（HF 上确实没有对应 `.pt`）。
   - 建议：`/voices` 列出有效的编号音色；无效音色返回 400/404 并在 body 中说明“编号不存在”；README 改为“稀疏 ID，以 /voices 为准”。
2. **实际有效的 v1.1-zh 中文编号音色**（从 HF `voices/` 目录拉取）：
   ```text
   zf: zf_001 zf_002 zf_003 zf_004 zf_005 zf_006 zf_007 zf_008
       zf_017 zf_018 zf_019 zf_021 zf_022 zf_023 zf_024 zf_026 zf_027 zf_028
       zf_032 zf_036 zf_038 zf_039 zf_040 zf_042 zf_043 zf_044 zf_046 zf_047
       zf_048 zf_049 zf_051 zf_059 zf_060 zf_067 zf_070 zf_071 zf_072 zf_073
       zf_074 zf_075 zf_076 zf_077 zf_078 zf_079 zf_083 zf_084 zf_085 zf_086
       zf_087 zf_088 zf_090 zf_092 zf_093 zf_094 zf_099
   zm: zm_009 zm_010 zm_011 zm_012 zm_013 zm_014 zm_015 zm_016 zm_020 zm_025
       zm_029 zm_030 zm_031 zm_033 zm_034 zm_035 zm_037 zm_041 zm_045 zm_050
       zm_052 zm_053 zm_054 zm_055 zm_056 zm_057 zm_058 zm_061 zm_062 zm_063
       zm_064 zm_065 zm_066 zm_068 zm_069 zm_080 zm_081 zm_082 zm_089 zm_091
       zm_095 zm_096 zm_097 zm_098 zm_100
   ```
3. **服务地址漂移**：网关 README 写 `192.168.50.246`，本次实测为 `192.168.50.249`（DHCP）。建议在路由器上给 Windows 主机做静态租约，或在 README 标注“以实际 IP 为准”。
4. **精品线未安装**：`voices.yaml` 里 `hero_boy`/`villain_m` 仍是 `enabled: false`，`indextts` worker 未启动。要改善童声音质，这是最关键的一步。

### 6.4 调优路径（按收益排序）

1. **安装并启动 IndexTTS-2.5 worker**（网关 summary 的 P1，约 25 GB）：用 10–20 秒目标童声参考音频，启用 `hero_boy`/`villain_m` 或注册新音色；App 端只需继续传逻辑音色名，无需改接口。
2. **试听 v1.1-zh 编号音色并重映射**（summary 的 P2）：从上面的有效 ID 里挑 1–2 个更“动画”的声线，在 `voices.yaml` 把 `girl_9y`/`boy_8y` 的 `voice` 改成编号 ID。仍受 82M 模型上限，但通常比 v1.0 具名音色自然。
3. **App/网关试听工具**：本仓库 `scripts/tts_gateway_probe.py --text ... --voice zf_001` 可直接试听编号音色；后续 MVP-2 会在设置页加“自定义音色 ID / A-B 试听”。
4. **质量基线**：如果 IndexTTS 仍不满足，可继续用已接入的 EdgeTTS 预生成（晓晓/云夏/小艺），或评估 CosyVoice2/Fish-Speech/Spark-TTS + 童声参考音频；这些属于网关侧替换，App 的 `Gateway-<voice>` 缓存键无需变化。
