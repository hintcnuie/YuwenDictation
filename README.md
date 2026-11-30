# 汉字探险：四年级上册听写闯关（YuwenDictation）

> 一个人教版四年级上册的汉字听写闯关游戏：孩子选关卡 → 看 C++ 任务简报 → 点“运行” → 听儿童化语音写词 → 家长勾选 → 三星/经验/能量币结算 → 错词复习。
>
> 当前阶段：**MVP-1 已实现（拍照自动评分版）；MVP-2 规划完成，语音质量、拍照方向纠正、Windows core CI 已落地；PR #148 待人工 Review**。
>
> 本轮包含：地图 → C++ 任务简报 → 儿童语音听写（屏幕中央显示拼音）→ 打印听写纸（姓名/班级/课时）→ 拍照/导入 → Apple Vision 本地 OCR → 对齐评分 → 家长确认 → 三星/XP/能量币结算 → 错词复习；全流程为浅蓝科技配色，左上角小葵吉祥物会随场景给出提示。

## 状态

- 仓库：私有（private）
- 看板：[YuwenDictation — MVP Kanban](https://github.com/users/hintcnuie/projects/2)
  - 首次打开 `Kanban` 视图后，点一次 `Group by → Status`（GitHub API 不支持写分组），即可看到 Backlog / Ready / In Progress / In Review / Done / Blocked 列。
  - 另有 `Human Review Queue` 视图，已过滤为 `status:"In Review"`，专门放待人工 Review 的任务。
- Sprint 0：9 个技术验证 Issue（语音、打印、摄像头、ArUco、识别基准、游戏壳、离线）
- MVP-1：13 个用户故事 + 32 个开发任务（含“拍照自动评分” #43 / #44–#48，以及视觉/听写体验升级 #50 / #51–#55），见 [Issue 映射](docs/github-issue-map.md)
- 已实现：地图/简报/听写/拍照评分/结算/错词复习/PDF 听写纸；视觉升级详见 [UI 与听写体验升级](docs/08-UI与听写体验升级.md)
- 设置页：`T-M1-018`（#38）已实现，详见 [设置页](docs/09-设置页.md)
- 当前分支：`feat/114-windows-core-ci`（PR [#148](https://github.com/hintcnuie/YuwenDictation/pull/148)，stacked on `feat/62-vocab-labels`）；包含 LAN IndexTTS、拍照方向、Windows core CI 与 MVP-2 规划
- MVP-2：5 个 Epic / 20 个 Story / 57+ Task，见 [MVP-2 规划](docs/11-MVP2规划.md) 与 Issue #66–#151
- CI：Windows core（`windows-2022`）与 macOS（构建 + core_tests + ui-smoke）均已通过
- 已 Done：`T-M1-001 初始化仓库与工程骨架`（#1）

## 最近进展（2026-11-30）

- **语音**：App 接入局域网 IndexTTS-2.5，音色更新为 `girl_real`（默认）/`boy_hero`/`girl_jie` 等 6 个；本地语音卡片新增语速滑块；gateway `speed` bug 已验证修复；220 词 fresh 预热完成。
- **拍照**：`PhotoService` 自动方向纠正 + 手动旋转 + OCR EXIF 支持。
- **规划**：MVP-2 拆成 5 Epic / 20 Story / 57+ Task，Issue 父子关联、Issue 模板与 Project #2 看板已建立。
- **工程**：Windows core CI + macOS CI 通过；Windows Qt GUI 仍待 Epic #68。
- **现状**：网关 `192.168.50.249:8080` 最近一次检查不可达；若音色有更新，恢复后需 `--fresh` 重预热。详见 [本轮开发纪要](docs/12-本轮开发纪要.md)。

## 已确认的产品决策

| 决策 | 结论 |
|---|---|
| 教材 | 人教版四年级上册；主表 220 词 + 易错表 220 词 |
| “运行” | **只是开始任务按钮**，不编译/执行 C++ 代码 |
| 听写纸 | 额外打印；HP LaserJet MFP M132snw（192.168.50.40），A4 |
| 拍照 | 本机摄像头选择 + 图片导入；自动方向纠正 + 手动旋转；macOS 先行，Windows 下个 MVP；iPhone 连续互通现在支持，Android 后续 |
| 视觉模型 | 精准优先：Qwen3-VL-8B 复核 + 4B 快速兜底 + Apple Vision 快筛；先快后准 |
| 语音 | 本机 Tingting 离线默认；EdgeTTS 童声（小艺/云夏/晓晓）“按钮联网预热、听写离线播放”；可选家庭局域网 `tts-gateway`（IndexTTS-2.5 真人童声：`girl_real`/`boy_hero`/`girl_jie`/`hero_boy`/`news_f`/`villain_m`；语速用 `duration_factor=145/rate`，音高不支持；仅局域网、用户显式启用）；Beezee TTS 后续评估 |
| 游戏化 | 首发皮肤“方块探险者”；闯关、三星、XP、能量币、原创/CC0 音频；非暴力、无广告/内购/抽卡 |
| 数据 | 图片默认保留，不自动删除；支持手动删除 |

## 文档

- [需求分析与用户故事（v0.2）](docs/01-需求分析与用户故事.md)
- [本机环境、语音、打印与模型分析（v0.2）](docs/02-本机环境与语音模型分析.md)
- [游戏化设计（方块探险者）](docs/03-游戏化设计.md)
- [MVP-1 用户故事与任务分解](docs/04-MVP1-用户故事与任务分解.md)
- [GitHub 协作与看板规则](docs/05-GitHub协作与看板.md)
- [MVP-1 实现说明（拍照自动评分版）](docs/06-MVP1-实现说明.md)
- [EdgeTTS 预生成（可选，离线播放）](docs/07-EdgeTTS预生成.md)
- [UI 与听写体验升级（浅蓝主题/吉祥物/拼音/听写纸信息栏）](docs/08-UI与听写体验升级.md)
- [设置页（语音/音量/专注模式/数据）](docs/09-设置页.md)
- [局域网 TTS 网关（可选语音源）](docs/10-局域网TTS网关.md)
- [MVP-2 规划（Epic → Story → Task）](docs/11-MVP2规划.md)
- [本轮开发纪要（2026-11-30）](docs/12-本轮开发纪要.md)
- [macOS 打包（DMG/ZIP/签名）](docs/13-macOS打包.md)
- [Issue 映射](docs/github-issue-map.md)
- [测试记录与覆盖率](docs/测试记录与覆盖率.md)

## 构建与运行

依赖：CMake ≥ 3.25、系统 `make`（或可用的 Ninja）、C++20 编译器（macOS 用 Apple clang）、macOS 13+。
本轮不依赖 Qt/OpenCV/llama.cpp；使用 AppKit、AVFoundation、Vision、ffmpeg、`say`/`afconvert`。

```bash
cmake --preset macos-debug
cmake --build --preset macos-debug
open build/macos-debug/yuwen_dictation.app
# 或
./build/macos-debug/yuwen_dictation.app/Contents/MacOS/yuwen_dictation
```

CLion：打开项目根目录，选择 `CMakeLists.txt`，使用 `macos-debug` 预设；目标 `yuwen_dictation` 为 macOS App Bundle。

可移植核心（与 Windows CI 相同，不构建 AppKit）：

```bash
cmake -S . -B build/core-only -DYWD_CORE_ONLY=ON -DCMAKE_BUILD_TYPE=Debug
cmake --build build/core-only
ctest --test-dir build/core-only --output-on-failure
```

GitHub Actions：`.github/workflows/windows-core.yml` 在 `windows-2022` 编译并运行 `core_tests`；`.github/workflows/macos.yml` 构建 App 并运行 core_tests + ui-smoke。

### 打包（DMG / ZIP）

```bash
./scripts/package_macos.sh
```

默认 Release + Universal（Intel/Apple Silicon），产物在 `build/package/`，包含 DMG、ZIP 和 SHA256 校验和。详见 [macOS 打包](docs/13-macOS打包.md)。

### 测试

```bash
ctest --test-dir build/macos-debug --output-on-failure
./build/macos-debug/yuwen_dictation.app/Contents/MacOS/yuwen_dictation --self-test
./build/macos-debug/yuwen_dictation.app/Contents/MacOS/yuwen_dictation --ui-smoke
```

当前测试覆盖：数据 220 词、匹配/错字/低置信/跳行、三星/XP/能量币、Leitner、存档 round-trip、TTS 生成与网关音色/语速映射、拍照方向纠正、摄像头枚举、PDF 生成、打印体 OCR 3/3、手写体 OCR 2/3、拼音转换（含声调/无汉字）、Logo 资源加载、设置默认值/越界限制/持久化/损坏回退、UI 页面构建。2026-11-30 实测：core_tests 49、self_test 104（离线）/109（真实网关+照片）。

## 目录

```
data/            主词语表 + 易错频次分析
docs/            需求、技术分析、游戏化、MVP 任务、协作规则
scripts/         开发/运维脚本（含 GitHub bootstrap）
src/             C++/ObjC++ 源码：core/data/services/ui + 自测
assets/          原创/CC0 音频、皮肤、字体（CREDITS 记录许可证）
images/          吉祥物 Logo（logo.png，随 App Bundle 打包）
tests/           核心单元测试 + 自测入口
models/          本地模型（不提交；下载脚本管理）
```

## 离线与隐私

- 运行时**不访问外网**：无遥测、无云同步、无在线排行榜。
- EdgeTTS 仅在用户点击“预热语音包”（或手动运行脚本）时联网；生成后缓存为 WAV，听写时离线播放；未预热/缓存缺失回退本机 Tingting。
- 可选家庭局域网 `tts-gateway`：默认关闭，需在设置页显式启用；只访问家庭局域网内自建服务，不经过外网，连不上自动回退 Edge/本机。当前网关为 IndexTTS-2.5，语速用 `duration_factor=145/rate`，音高不支持；主机最近一次检查不可达，恢复后若音色有更新请用 `--fresh` 重新预热。
- 照片、成绩、语音只保存在本机；图片默认保留，支持手动删除。
- 本轮拍照评分使用 Apple Vision（系统内置、本地）；Qwen3-VL 8B 复核将在 Sprint 0 基准后接入，届时仅绑定 `127.0.0.1`。
- 摄像头拍照通过本机 `ffmpeg`；首次使用需给 CLion/Terminal 授予摄像头权限；导入图片不受影响。

## 路线图

| 阶段 | 内容 | 状态 |
|---|---|---|
| Sprint 0 | 音色/EdgeTTS、打印、摄像头、ArUco、识别基准、游戏壳、离线核查 | 部分验证完成；Qwen 8B 待后续 |
| MVP-1 | 地图 → C++ 简报 → 拼音提示听写 → 打印（含姓名/班级/课时）→ 拍照/导入 → Vision OCR → 确认 → 三星/错词复习；浅蓝 UI + 小葵吉祥物 + 设置页 + EdgeTTS 童声预热 | **已实现，In Review** |
| MVP-2 | 语音质量/音色管理、拍照透视与取景、Windows Qt、家长报告、CI 与协作 | 规划完成；语音、拍照方向、Windows core CI 已落地（PR #148） |
| Windows | Qt 6 GUI、摄像头/OCR/打印、安装包 | Epic #68；core CI 已通过，GUI 分批实现 |

## 贡献与追踪

所有开发任务以 GitHub Issue 为准；提交/PR 必须引用 Issue；任务进入 `In Review` 后，必须由人工 Review 通过（`Human Review = Approved`）才能移到 `Done`。详见 [CONTRIBUTING.md](CONTRIBUTING.md) 与 [看板规则](docs/05-GitHub协作与看板.md)。

## 许可证

私有项目，暂未选择开源许可证。第三方依赖、模型、音频、字体的许可证将记录在 `THIRD_PARTY_NOTICES.md` / `assets/CREDITS.md`。
