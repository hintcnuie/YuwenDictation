# 汉字探险：四年级上册听写闯关（YuwenDictation）

> 一个人教版四年级上册的汉字听写闯关游戏：孩子选关卡 → 看 C++ 任务简报 → 点“运行” → 听儿童化语音写词 → 家长勾选 → 三星/经验/能量币结算 → 错词复习。
>
> 当前阶段：**Sprint 0（技术验证）**；第一个 MVP（MVP-1）Backlog 已建立并进入看板。

## 状态

- 仓库：私有（private）
- 看板：[YuwenDictation — MVP Kanban](https://github.com/users/hintcnuie/projects/2)
  - 首次打开 `Kanban` 视图后，点一次 `Group by → Status`（GitHub API 不支持写分组），即可看到 Backlog / Ready / In Progress / In Review / Done / Blocked 列。
  - 另有 `Human Review Queue` 视图，已过滤为 `status:"In Review"`，专门放待人工 Review 的任务。
- Sprint 0：9 个技术验证 Issue，全部 `Ready`
- MVP-1：11 个用户故事 + 22 个开发任务，见 [Issue 映射](docs/github-issue-map.md)
- 当前进行中：`T-M1-001 初始化仓库与工程骨架`（#1，等待人工 Review）

## 已确认的产品决策

| 决策 | 结论 |
|---|---|
| 教材 | 人教版四年级上册；主表 220 词 + 易错表 220 词 |
| “运行” | **只是开始任务按钮**，不编译/执行 C++ 代码 |
| 听写纸 | 额外打印；HP LaserJet MFP M132snw（192.168.50.40），A4 |
| 拍照 | 本机摄像头选择 + 图片导入；macOS 先行，Windows 下个 MVP；iPhone 连续互通现在支持，Android 后续 |
| 视觉模型 | 精准优先：Qwen3-VL-8B 复核 + 4B 快速兜底 + Apple Vision 快筛；先快后准 |
| 语音 | 本机 Tingting 离线默认；EdgeTTS 仅“联网预生成、离线播放”；Beezee TTS 后续评估 |
| 游戏化 | 首发皮肤“方块探险者”；闯关、三星、XP、能量币、原创/CC0 音频；非暴力、无广告/内购/抽卡 |
| 数据 | 图片默认保留，不自动删除；支持手动删除 |

## 文档

- [需求分析与用户故事（v0.2）](docs/01-需求分析与用户故事.md)
- [本机环境、语音、打印与模型分析（v0.2）](docs/02-本机环境与语音模型分析.md)
- [游戏化设计（方块探险者）](docs/03-游戏化设计.md)
- [MVP-1 用户故事与任务分解](docs/04-MVP1-用户故事与任务分解.md)
- [GitHub 协作与看板规则](docs/05-GitHub协作与看板.md)
- [Issue 映射](docs/github-issue-map.md)
- [测试记录与覆盖率](docs/测试记录与覆盖率.md)

## 构建（当前为最小骨架）

依赖：CMake ≥ 3.25、系统 `make`（或可用的 Ninja）、C++20 编译器（macOS 用 Apple clang）。Qt/OpenCV/llama.cpp 在 Sprint 0/后续任务中接入。

```bash
cmake --preset macos-debug
cmake --build --preset macos-debug
./build/macos-debug/yuwen_dictation
```

CLion：打开项目根目录，选择 `CMakeLists.txt`，使用 `macos-debug` 预设；运行工作目录设为项目根目录。

## 目录

```
data/            主词语表 + 易错频次分析
docs/            需求、技术分析、游戏化、MVP 任务、协作规则
scripts/         开发/运维脚本（含 GitHub bootstrap）
src/             C++ 源码（当前仅最小入口）
assets/          原创/CC0 音频、皮肤、字体（CREDITS 记录许可证）
tests/           单元/集成测试（后续）
models/          本地模型（不提交；下载脚本管理）
```

## 离线与隐私

- 运行时**不联网**：无遥测、无云同步、无在线排行榜。
- EdgeTTS 仅在“预生成语音”时联网；生成后缓存为 WAV，听写时离线播放；缓存缺失回退本机 Tingting。
- 照片、成绩、语音只保存在本机；图片默认保留，支持手动删除。
- 本地视觉模型（MVP-2）通过 `llama-server` 绑定 `127.0.0.1`，不对外监听。

## 路线图

| 阶段 | 内容 | 状态 |
|---|---|---|
| Sprint 0 | 音色/EdgeTTS、打印、摄像头、ArUco、识别基准、游戏壳、离线核查 | Ready |
| MVP-1 | 地图 → C++ 任务简报 → 运行 → 听写 → 家长勾错词 → 三星结算 → 错词复习 | Backlog |
| MVP-2 | 打印格纸 → 拍照/导入 → 校正切格 → 本地识别 → 家长确认 → 结算 | 规划 |
| 后续 | Boss、皮肤/基地、家长报告、Windows、Android 互通 | 规划 |

## 贡献与追踪

所有开发任务以 GitHub Issue 为准；提交/PR 必须引用 Issue；任务进入 `In Review` 后，必须由人工 Review 通过（`Human Review = Approved`）才能移到 `Done`。详见 [CONTRIBUTING.md](CONTRIBUTING.md) 与 [看板规则](docs/05-GitHub协作与看板.md)。

## 许可证

私有项目，暂未选择开源许可证。第三方依赖、模型、音频、字体的许可证将记录在 `THIRD_PARTY_NOTICES.md` / `assets/CREDITS.md`。
