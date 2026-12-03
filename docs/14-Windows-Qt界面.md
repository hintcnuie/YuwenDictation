# 14 · Windows Qt 界面（Story #80）

- 日期：2026-12-01
- 分支：`feat/80-windows-qt-ui`（已合并到 `main`）
- 关联：Epic #68（Windows MVP）、Story #80（Qt 应用外壳与页面）
- 任务：#117 Qt 环境与构建文档、#118 主窗口/导航/主题、#119 词汇表/简报/设置页、#120 听写页与计时/播放、#121 拍照/结果/结算/错词页
- 前置：Story #79 / Task #115（跨平台路径、设置、存档抽象）；上一轮只落地了纯 C++ core 与 Windows core CI，本轮补齐该层。

## 1. 范围

本轮交付 **Qt 6 桌面外壳与全部 MVP 页面**，让 Windows 构建拥有与 macOS 等价的导航、听写、家长确认、结算与错词复习流程：

| 页面 | 状态 |
|---|---|
| 主窗口、顶部导航、浅蓝主题、吉祥物气泡 | 完成 |
| 词汇表（单元卡片、关卡星级、滚动到第一单元） | 完成 |
| C++ 任务简报（复用 `buildBriefingCode`） | 完成 |
| 听写（拼音、重播/暂停/跳过、重复与等待计时、退出清理） | 完成 |
| 拍照/结果/家长确认（导入图片 + 手动勾选降级） | 完成 |
| 结算（三星/XP/能量币/连击） | 完成 |
| 错词本与错词复习（Leitner） | 完成 |
| 设置（语速/音高/等待/重复/音量/专注/Edge/网关/数据） | 完成 |

摄像头采集、方向纠正、Windows OCR、打印 PDF、安装包仍分别归 Story #82 / #83，本轮按钮以禁用状态和说明呈现，不伪装为已实现。

## 2. 架构

```text
src/platform/   纯 C++，无 Qt / Foundation，Windows core CI 可测试
  Json.*               最小 UTF-8 JSON DOM（解析/序列化）
  Paths.*              AppData / 资源根 / UTF-8 路径
  BookRepository.*     词语表 + 易错元数据 + pinyin.json 加载
  SettingsRepository.* AppSettings、范围钳制、音色迁移、settings.json
  ProgressRepository.* GameProfile、progress.json（与 macOS 同 schema）
  CacheKeys.*          FNV-1a64 缓存键、IndexTTS duration_factor、网关 URL
  VoiceProfiles.h      Edge/网关音色 ID、显示名、旧 Kokoro 迁移

src/qt/         Qt 6 Widgets
  main.cpp             入口、--ui-smoke、临时数据目录
  AppTheme.*           浅蓝科技主题 QSS / Fusion 调色板
  Widgets.*            通用标签/按钮/卡片/星级
  SpeechService.*      网关缓存 → 网关实时合成 → Edge 缓存 → 本机语音
  AudioService.*       BGM 循环 + SFX
  Pages.*              词汇表/简报/听写/拍照/结算/错词/设置
  MainWindow.*         状态机、页面切换、计时、评分落库、设置应用
```

关键复用：

- 评分、星级、Leitner、日期、简报代码、组合连击全部来自 `src/core`，未在 Qt 层复制规则。
- 缓存键与 macOS 逐字节一致（`CacheKeys` 测试固定了 `6b2c1822727c4886` 等已知值），因此 macOS 已预热的 220 词 `tts/` 缓存可直接复用。
- `settings.json` / `progress.json` schema 与 macOS 相同，同一台机器上的 AppKit 与 Qt 版本共享设置和存档。
- 拼音不依赖系统 API：`scripts/gen_pinyin.swift` 在 macOS 上用离线 `Mandarin-Latin` 转换生成 `data/pinyin.json`（220 词），Windows/Linux 直接读取。

## 3. 构建与运行（#117）

### macOS 开发/走查

```bash
# Qt 6.11 已安装在 ~/Qt/6.11.0/macos
cmake --preset qt-debug
cmake --build --preset qt-debug
./build/qt-debug/yuwen_dictation_qt

# 无窗口构建冒烟
QT_QPA_PLATFORM=offscreen ./build/qt-debug/yuwen_dictation_qt --ui-smoke
ctest --test-dir build/qt-debug --output-on-failure
```

`qt-debug` 预设使用 `CMAKE_PREFIX_PATH=$HOME/Qt/6.11.0/macos`，并开启 `YWD_QT_UI=ON`。

### Windows

完整的逐步说明（依赖、配置、编译、测试、`windeployqt`、ZIP、常见问题）见 README 的 **“Windows 手工编译与打包（x64，Story #80）”** 一节。摘要：

```powershell
$env:QT_ROOT = "C:\Qt\6.11.0\msvc2022_64"
$env:PATH = "$env:QT_ROOT\bin;$env:PATH"

cmake --preset windows-qt -DCMAKE_PREFIX_PATH=$env:QT_ROOT
cmake --build --preset windows-qt-release --parallel
ctest --test-dir build\windows-qt -C Release --output-on-failure
build\windows-qt\Release\yuwen_dictation_qt.exe
```

打包含两种方式（README 有逐条命令）：

```powershell
# 一键：配置 + Release 构建 + 测试 + install + windeployqt + ZIP + SHA256
powershell -ExecutionPolicy Bypass -File scripts\package_windows.ps1 `
  -QtRoot C:\Qt\6.11.0\msvc2022_64

# 或手工：cmake --install ...；windeployqt --release --compiler-runtime ...
```

实现要点：

- 目标使用 `qt_add_executable`，并在 Windows 上设置 `WIN32_EXECUTABLE TRUE`：双击运行不出现控制台窗口；窗口/任务栏图标使用 `images/logo.png`，exe 文件图标来自 `resources/app.rc` + `resources/app.ico`（由 logo 生成）。
- post-build 将 `data/`、`assets/`、`images/` 复制到 `<exe>/resources/`，与 `platform::resourceRoot()` 的 `<exe>/resources` 查找顺序一致；`cmake --install` 同时安装 exe 与 `resources/`。
- 开发运行需要 `PATH` 含 `QT_ROOT\bin`；打包后 `windeployqt` 把 Qt DLL、平台插件和 Multimedia/FFmpeg 插件放到 exe 旁，目标机无需安装 Qt。
- 默认不构建 Qt：`cmake --preset macos-debug` 与 Windows core CI 仍保持无 Qt 依赖。
- MSVC 增加 `/utf-8`，保证中文源码与数据字面量一致。

## 4. 页面与交互实现

### 4.1 主窗口（#118）

- 1100×760，顶部浅蓝栏：吉祥物、标题、★/XP/能量币、词汇表、错词本、声音/音乐开关、设置。
- 页面容器按导航整体重建（与 AppKit 的状态机一致）；离开听写页统一取消计时器并停止播放。
- 吉祥物气泡 4 秒后自动隐藏；专注模式下隐藏吉祥物与气泡、关闭 BGM。

### 4.2 词汇表 / 简报 / 设置（#119）

- 地图按单元渲染卡片，关卡按钮显示 `第N课 · N词  ★★☆`；打开时滚动到第一单元（修复了 Qt 默认聚焦导致的下滚）。
- 简报复用 `buildBriefingCode`，保持 `using namespace std;`、无 `std::`、`string words[]` 的儿童可读规则；禁用打印按钮并提示 #128。
- 设置页两栏布局：
  - 听写节奏：语速 100–220、音高 30–80（注明 IndexTTS 不支持音高）、等待 3–15 秒、重复 1–3 遍。
  - 声音与专注：语音/音效/音乐/专注模式；语音/音乐/音效音量。
  - 音色与语音源：Edge 音色、Edge 缓存开关、局域网网关开关/地址/6 个 IndexTTS 音色、检测服务、试听当前音色。
  - 数据与维护：数据目录、打开目录、清理语音缓存、清理照片、重置设置（均二次确认）。
- 任何控件变更即时保存并应用；设置页与顶部开关共享同一个 `AppSettings`。

### 4.3 听写（#120）

- 打开页面后在后台线程顺序准备全部词语音频，逐词显示准备进度；完成后启用控制按钮并开始。
- 屏幕中央只显示拼音（来自 `pinyin.json`），不显示汉字。
- 播放时长由 WAV `fmt`/`data` 块计算；按 `重复次数 × 时长 + 间隔 + 等待` 推进，支持重播、暂停/继续、跳过、完成。
- 语音不可用时仍按等待秒数自动进入下一词，不阻塞听写。
- 离开页面、暂停、重播、完成后都会清理 3 个计时器并停止播放。

### 4.4 拍照确认 / 结算 / 错词（#121）

- 拍照页：`导入图片`（`QImageReader` 自动应用 EXIF 方向）+ 手动状态表（正确/错误/待确认）、全部正确、确认结算；摄像头与 OCR 按钮禁用并标注 US-2-12。
- 确认后按 AppKit 相同逻辑调用 `computeReward`、`applyReview`、`todayDayNumber` 更新 `GameProfile` 并写入 `progress.json`，随后进入结算。
- 结算页显示星级、XP/能量币/连击/答对数量、鼓励语与建议；下一关、再来一次、错词本、回词汇表。
- 错词本按错误次数排序，展示 Box 与易错分析；开始复习取前 10 个错词进入听写，结算按 `review` 记录。

### 4.5 语音实现（Story #81 的前置最小集）

`SpeechService` 与 macOS 的顺序一致：

```text
网关缓存 → 网关实时 POST /tts（12 s 超时、60 s 熔断）
        → Edge 预生成缓存 → 本机语音
```

- 网关请求：`text=词语。`、`voice`、`speed=1.0`、`duration_factor=clamp(145/rate, 0.5, 2.0)`，仅返回合法 WAV 时写入缓存。
- 本机回退：macOS `say` + `afconvert`；Windows PowerShell `System.Speech`（SAPI，语速近似映射）；Linux 尝试 `espeak-ng`。Windows 精细音色/音高选择留给 #124。
- 播放：`QMediaPlayer` + `QAudioOutput`，音量来自设置；静音时仍保留计时推进。

## 5. 测试与验证

```bash
cmake --preset qt-debug
cmake --build --preset qt-debug
ctest --test-dir build/qt-debug --output-on-failure
```

2026-12-01 本机（macOS x86_64，Qt 6.11）：

| 测试 | 结果 |
|---|---|
| `core_tests` | 49 项通过（不变） |
| `platform_tests` | 70 项通过（新增） |
| `qt_ui_smoke` | 通过（offscreen 构建全部页面） |
| `self_test` | 104 项通过（离线，不变） |
| CTest | 4/4 通过 |

`platform_tests` 覆盖：JSON 解析/转义/代理对/往返、缓存键与 macOS 已知值一致、duration_factor、网关 URL 归一化、音色迁移、设置默认值/钳制/持久化/损坏回退、存档 round-trip、220 词/21 关/5 单元数据、`奇观 → qí guān` 拼音表。

人工走查（真实窗口截图）：地图（第一单元置顶）、简报（浅色代码纸）、设置（两栏无横向溢出、读取既有 settings.json）、听写（`qí guān` 大字拼音与进度）、拍照确认（11 行手动勾选）、结算（三星 +305 XP/25 能量币/连击 ×5，顶部统计同步）。

> 走查时真实运行完成了一次第 1 课结算，已写入本机 `progress.json`；如需保持原存档，请在人工 Review 时清理（本轮未自动删除用户数据）。

2026-12-03 打包相关复查（macOS 本机）：Qt Release 构建、`ctest` 4/4、`--ui-smoke` 均通过；post-build 的 `build/qt-debug/resources/` 含 `data/`（含 `pinyin.json`）、`assets/`、`images/`；`cmake --install --prefix /tmp/ywd_install` 正确产出 `yuwen_dictation_qt` 与 `resources/`。Windows 上的 MSVC 编译、`windeployqt` 与目标机运行由用户在 Windows 电脑手工验证。

## 6. 未覆盖与后续

- **摄像头/方向/OCR**：US-2-12（#125–#127）；当前拍照按钮禁用、分析按钮禁用，导入图片未做透视/自动方向评分。
- **打印/PDF**：US-2-13（#128）；简报页按钮禁用。
- **安装包/发布**：**手工打包路径已提供**（`cmake --install` + `windeployqt` + `scripts/package_windows.ps1`，README 有逐步说明）；正式签名、自动构建/上传与目标机验证仍归 #129–#130 / #132。
- **Windows CI**：#131–#132（本轮未把 Qt 构建加入 CI；Windows core CI 会自动覆盖新增 `ywd_platform` 与 `platform_tests`）。
- **SAPI 细节**：#124（音色选择、真实 Windows 播放验证）。
- **语音包管理**：缓存统计/清理/预热 UI（#100–#101）；当前设置页只提供清理与 Edge 缓存开关。
- **可访问性**：关卡按钮为便于滚动定位设为 `NoFocus`，键盘 Tab 导航需在后续补齐。
- **风险**：网关不可达时首次实时合成会等待超时（随后 60 秒熔断并回退），预生成缓存可避免；Windows 实机音质、摄像头与 OCR 尚未验证。
