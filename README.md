# 汉字探险：四年级上册听写闯关（YuwenDictation）

> 一个人教版四年级上册的汉字听写闯关游戏：孩子选关卡 → 看 C++ 任务简报 → 点“运行” → 听儿童化语音写词 → 家长勾选 → 三星/经验/能量币结算 → 错词复习。
>
> 当前阶段：**MVP-1 已实现（拍照自动评分版）；MVP-2 语音/拍照方向/Windows core CI 已合并到 main（`98fda8c`）；Windows Qt 6 外壳与全部 MVP 页面已实现并合并到 main（Story #80）**。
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
- 当前分支：`main`（合并提交 `98fda8c`）；此前 `feat/114-windows-core-ci`/PR [#148](https://github.com/hintcnuie/YuwenDictation/pull/148) 已合并
- MVP-2：5 个 Epic / 20 个 Story / 57+ Task，见 [MVP-2 规划](docs/11-MVP2规划.md) 与 Issue #66–#151
- CI：Windows core（`windows-2022`）通过；macOS 本地构建 + core_tests + ui-smoke 通过，Actions macOS 队列较慢
- Windows Qt 6：Story #80 主窗口/导航/主题与词汇表/简报/听写/设置/拍照确认/结算/错词页已实现（#117–#121）；可按下方 **Windows 手工编译与打包** 在 Windows 机器上自行构建 ZIP，见 [Windows Qt 界面](docs/14-Windows-Qt界面.md)
- 已 Done：`T-M1-001 初始化仓库与工程骨架`（#1）

## 最近进展（2026-12-28）

- **重难点词优先练习**（#158）：听写开始时把本课 `difficulty=较难` 或 `risk=高` 的词排在前面（组内保持课本原顺序），错词复习也优先排重难点词；macOS 与 Qt 两条入口一致。
- **四上词表核对**：8 单元 21 节 220 词与听写纸仓库 v1.0.0 一致（含「陵墓」），重难点词共 22 个；听写纸仓库新增英语单词默写纸，本应用仍专注语文。

## 最近进展（2026-12-03）

- **Windows 手工编译/打包**：Qt 目标改为 WIN32 GUI 子系统（无控制台窗口）、自动复制 `resources/`、增加 `cmake --install` 规则与 `windeployqt` 打包脚本；README 新增逐步说明。
- **窗口图标**：Qt 应用使用 `images/logo.png` 作为窗口/任务栏图标。
- **产物**：`scripts/package_windows.ps1` 可一键配置、构建 Release、测试、安装、`windeployqt` 并生成 ZIP/SHA256；也可按 README 手工执行。
- **待实机验证**：Windows 上的编译、SAPI 播放、摄像头/OCR/打印仍需在 Windows 机器上验证（#125–#128）。

## 最近进展（2026-12-01）

- **Windows Qt 界面**：新增 `src/platform`（纯 C++ JSON/路径/设置/存档/缓存键）与 `src/qt`（Qt Widgets 外壳、7 个页面）。
- **可复用资产**：`settings.json`/`progress.json`/`tts/` 与 macOS 同 schema、同缓存键；`data/pinyin.json` 离线生成，Windows 无需系统拼音 API。
- **测试**：新增 `platform_tests`（70 项）与 `qt_ui_smoke`；Qt 构建 4/4 通过；Windows core CI 会自动覆盖新平台层。
- **待接入**：摄像头/方向/OCR（#125–#127）、打印 PDF（#128）、安装包（#129–#130）、Qt CI（#131–#132）。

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
- [Windows Qt 界面（Story #80）](docs/14-Windows-Qt界面.md)
- [Issue 映射](docs/github-issue-map.md)
- [测试记录与覆盖率](docs/测试记录与覆盖率.md)

## 构建与运行

依赖：CMake ≥ 3.25、系统 `make`（或可用的 Ninja）、C++20 编译器（macOS 用 Apple clang）、macOS 13+。
macOS AppKit 构建不依赖 Qt/OpenCV/llama.cpp；使用 AppKit、AVFoundation、Vision、ffmpeg、`say`/`afconvert`。Windows Qt 构建的依赖与步骤见下文。

```bash
cmake --preset macos-debug
cmake --build --preset macos-debug
open build/macos-debug/yuwen_dictation.app
# 或
./build/macos-debug/yuwen_dictation.app/Contents/MacOS/yuwen_dictation
```

CLion：打开项目根目录，选择 `CMakeLists.txt`，使用 `macos-debug` 预设；目标 `yuwen_dictation` 为 macOS App Bundle。

### Windows 手工编译与打包（x64，Story #80）

以下步骤在一台干净的 Windows 10/11 x64 上从源码手工编译、运行和打包，不需要 macOS。Qt 界面默认不参与构建，必须显式开启 `YWD_QT_UI=ON`。

#### 1. 安装依赖

- **Visual Studio 2022**（Community 即可），安装工作负载 **“使用 C++ 的桌面开发”**（MSVC v143、Windows 10/11 SDK）。
- **CMake ≥ 3.25**：装 VS 时勾选，或从 <https://cmake.org/download/> 安装并加入 `PATH`。
- **Qt 6.11（或 6.8 LTS）MSVC 2022 64-bit**：用 Qt Online Installer，选择 `msvc2022_64` 套件，并勾选 **Qt Multimedia**（Qt Widgets/Network/Concurrent 随基础安装提供）。安装目录通常为 `C:\Qt\6.11.0\msvc2022_64`。
- **MSVC 运行库**：打包时 `windeployqt --compiler-runtime` 会带上运行库；若目标机仍提示缺少 `vcruntime140.dll`，安装 [VC++ 2015–2022 x64 运行库](https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist)。
- 打包用 PowerShell 的 `Compress-Archive` 即可，无需额外工具。

> 注意：必须使用 **x64** 的 Qt 套件和 x64 的编译器，不能混用 32 位 Qt。

#### 2. 准备命令环境

推荐打开 **“x64 Native Tools Command Prompt for VS 2022”**（开始菜单搜索），然后：

```bat
set QT_ROOT=C:\Qt\6.11.0\msvc2022_64
set PATH=%QT_ROOT%\bin;%PATH%
```

在普通 PowerShell 中：

```powershell
$env:QT_ROOT = "C:\Qt\6.11.0\msvc2022_64"
$env:PATH = "$env:QT_ROOT\bin;$env:PATH"
```

`PATH` 里有 Qt 的 `bin` 后，开发期运行和 `ctest` 才能找到 Qt DLL 与 offscreen 插件。

#### 3. 配置

```bat
cd /d <仓库根目录>
cmake --preset windows-qt -DCMAKE_PREFIX_PATH=%QT_ROOT%
```

预设 `windows-qt` 使用 **Visual Studio 17 2022 / x64**。如果 Qt 装在别处，改 `-DCMAKE_PREFIX_PATH` 即可。配置成功时应看到类似 `Found Qt6 ...` 的输出。

如果使用 Ninja（需在 x64 Native Tools 命令提示符中）：

```bat
cmake -S . -B build\windows-qt-ninja -G Ninja ^
  -DCMAKE_BUILD_TYPE=Release -DYWD_QT_UI=ON ^
  -DCMAKE_PREFIX_PATH=%QT_ROOT%
cmake --build build\windows-qt-ninja --parallel
```

#### 4. 编译 Release

```bat
cmake --build --preset windows-qt-release --parallel
```

等价于：

```bat
cmake --build build\windows-qt --config Release --parallel
```

产物：

```text
build\windows-qt\Release\yuwen_dictation_qt.exe
build\windows-qt\Release\resources\data|assets|images
```

CMake 的 post-build 会把 `data/`、`assets/`、`images/` 复制到 exe 旁的 `resources/`；程序优先读取这里，因此构建目录可以直接运行，不依赖源码树路径。

#### 5. 运行（开发）

```bat
build\windows-qt\Release\yuwen_dictation_qt.exe
```

当前目录的 Qt DLL 不在 exe 旁，程序通过 `PATH` 里的 `QT_ROOT\bin` 找到它们。若双击提示缺 DLL，先回到第 2 步设置 `PATH`，或直接用 Qt Creator 打开 `CMakeLists.txt` 运行目标 `yuwen_dictation_qt`。

首次启动会创建：

```text
%APPDATA%\YuwenDictation\settings.json
%APPDATA%\YuwenDictation\progress.json
%APPDATA%\YuwenDictation\tts\
```

#### 6. 测试

```bat
ctest --test-dir build\windows-qt -C Release --output-on-failure
```

Windows 上会运行：

- `core_tests`：纯 C++ 规则
- `platform_tests`：JSON/路径/设置/存档/缓存键/拼音表（70 项）
- `qt_ui_smoke`：`QT_QPA_PLATFORM=offscreen` 构建全部 Qt 页面

`self_test` 是 macOS AppKit 专用目标，Windows 不构建。若 `qt_ui_smoke` 因找不到 Qt 平台插件失败，确认 `PATH` 包含 `%QT_ROOT%\bin`。

#### 7. 手工打包

```bat
set DIST=build\package-windows\YuwenDictation
if exist %DIST% rmdir /s /q %DIST%
mkdir %DIST%

cmake --install build\windows-qt --config Release --prefix %DIST%

%QT_ROOT%\bin\windeployqt.exe --release --compiler-runtime --no-translations ^
  %DIST%\yuwen_dictation_qt.exe

powershell -NoProfile -Command "Compress-Archive -Path '%DIST%\*' -DestinationPath 'build\package-windows\YuwenDictation-windows-x64.zip' -Force"
certutil -hashfile build\package-windows\YuwenDictation-windows-x64.zip SHA256
```

`cmake --install` 会放入 exe 和 `resources/`；`windeployqt` 会补齐 Qt DLL、平台插件（`platforms\qwindows.dll`、`qoffscreen.dll`）、Multimedia/FFmpeg 插件和 MSVC 运行库。最终 ZIP 解压后应直接双击 `yuwen_dictation_qt.exe` 运行。

也可以在 PowerShell 中一键完成配置、构建、测试、安装、部署和打包：

```powershell
powershell -ExecutionPolicy Bypass -File scripts\package_windows.ps1 -QtRoot C:\Qt\6.11.0\msvc2022_64
# 产物：build\package-windows\YuwenDictation-windows-x64.zip + SHA256SUMS.txt
```

#### 8. 发布前验证清单

- [ ] 在**未安装 Qt** 的 Windows 机器上解压 ZIP，双击 exe。窗口正常出现且**没有黑色控制台窗口**（已设置 WIN32 GUI 子系统）。
- [ ] 词汇表 → 第 1 课 → 简报 → 听写：屏幕显示拼音，语音可播放或按设置回退。
- [ ] 拍照页：导入一张听写纸照片，逐词选择正确/错误/待确认，确认后进入结算。
- [ ] 设置页：修改语速/音量后重启，设置仍保留（`%APPDATA%\YuwenDictation\settings.json`）。
- [ ] 结算后回到词汇表，关卡显示星级；错词本可开始复习。
- [ ] 无网络时：关闭网关并使用本机 SAPI，或使用已有缓存。

#### 9. 常见问题

| 现象 | 处理 |
|---|---|
| `Could not find a package configuration file for Qt6` | `CMAKE_PREFIX_PATH` 必须指向 `...\msvc2022_64`（不是 `msvc2019_64`/MinGW）；改完删除 `build\windows-qt` 重新配置。 |
| 运行提示缺 `Qt6Widgets.dll` 等 | 第 2 步的 `PATH` 未生效；或使用第 7 步 `windeployqt` 打包后运行。 |
| `windeployqt` 提示 “does not seem to be a Qt executable” | exe 未编译成功、位数不匹配，或 windeployqt 与 Qt 版本不一致。 |
| 没有声音 | 设置页确认“语音朗读”开启；网关不可达时首词可能等待约 12 秒后回退；本机 SAPI 需要系统装有中文语音（Windows 设置 → 时间和语言 → 语音）。 |
| 提示缺少 `vcruntime140.dll` | 安装 VC++ 2015–2022 x64 运行库，或重新执行 `windeployqt --compiler-runtime`。 |
| SmartScreen 拦截未签名 ZIP | 这是未签名程序的正常提示；测试机可选“更多信息 → 仍要运行”，正式分发需代码签名。 |
| 摄像头/OCR/打印按钮灰色 | 摄像头/方向/OCR 属于 US-2-12（#125–#127），打印属于 US-2-13（#128）；本轮可用“导入图片 + 手动勾选”。 |

默认不构建 Qt；`qt-debug`（macOS 开发走查）/ `windows-qt` / `windows-qt-release` 预设显式开启。架构与实现细节见 [Windows Qt 界面](docs/14-Windows-Qt界面.md)。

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

# Qt 界面（含 platform_tests + qt_ui_smoke）
ctest --test-dir build/qt-debug --output-on-failure
```

当前测试覆盖：数据 220 词、匹配/错字/低置信/跳行、三星/XP/能量币、Leitner、存档 round-trip、TTS 生成与网关音色/语速映射、拍照方向纠正、摄像头枚举、PDF 生成、打印体 OCR 3/3、手写体 OCR 2/3、拼音转换（含声调/无汉字）、Logo 资源加载、设置默认值/越界限制/持久化/损坏回退、UI 页面构建；新增 JSON/路径/跨平台设置与存档/缓存键/拼音表（`platform_tests` 70 项）与 Qt 页面冒烟。2026-12-01 实测：core_tests 49、platform_tests 70、qt_ui_smoke、self_test 104（离线）/109（真实网关+照片）；Qt 构建 CTest 4/4。

## 目录

```
data/            主词语表 + 易错频次分析 + 离线拼音表（pinyin.json）
docs/            需求、技术分析、游戏化、MVP 任务、协作规则
scripts/         开发/运维/打包脚本（GitHub bootstrap、拼音生成、macOS/Windows 打包）
src/core/        纯 C++ 规则（匹配/评分/Leitner/日期/简报）
src/platform/    纯 C++ 跨平台数据层（JSON/路径/设置/存档/缓存键）
src/data/        macOS 词语表加载（ObjC++）
src/services/    macOS 平台服务（TTS/音频/摄像头/OCR/PDF）
src/ui/          macOS AppKit 界面
src/qt/          Windows/macOS Qt 6 界面（Story #80）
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
| Windows | Qt 6 GUI、摄像头/OCR/打印、安装包 | Epic #68；core CI 已通过；Qt 外壳与 7 个页面已实现（Story #80）；摄像头/OCR/打印/安装包待 #82/#83 |

## 贡献与追踪

所有开发任务以 GitHub Issue 为准；提交/PR 必须引用 Issue；任务进入 `In Review` 后，必须由人工 Review 通过（`Human Review = Approved`）才能移到 `Done`。详见 [CONTRIBUTING.md](CONTRIBUTING.md) 与 [看板规则](docs/05-GitHub协作与看板.md)。

## 许可证

私有项目，暂未选择开源许可证。第三方依赖、模型、音频、字体的许可证将记录在 `THIRD_PARTY_NOTICES.md` / `assets/CREDITS.md`。
