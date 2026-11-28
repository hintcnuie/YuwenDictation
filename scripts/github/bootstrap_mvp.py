#!/usr/bin/env python3
"""Bootstrap YuwenDictation GitHub issues / project items.

Idempotent: existing issues are matched by title; existing project items are reused.
Requires: gh CLI authenticated with repo + project scopes.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
from typing import Any

REPO = "hintcnuie/YuwenDictation"
OWNER = "hintcnuie"
PROJECT_NUMBER = "2"
PROJECT_ID = "PVT_kwHOAD5Hhs4Btngu"

STATUS_FIELD = "PVTSSF_lAHOAD5Hhs4BtnguzhrwIkI"
STATUS = {
    "Backlog": "89c54cfe",
    "Ready": "02f5688a",
    "In Progress": "76a5ab85",
    "In Review": "815f8130",
    "Done": "67dada9d",
    "Blocked": "ee2e4ed2",
}
REVIEW_FIELD = "PVTSSF_lAHOAD5Hhs4BtnguzhrwJcA"
REVIEW = {
    "Pending": "0b40c485",
    "Approved": "12437be8",
    "Changes Requested": "6ce7b7eb",
}

MILESTONE_S0 = "Sprint 0 — 技术验证"
MILESTONE_M1 = "MVP-1 — 听写闯关核心"


def run(args: list[str]) -> subprocess.CompletedProcess[str]:
    proc = subprocess.run(args, text=True, capture_output=True)
    if proc.returncode != 0:
        raise RuntimeError(
            f"command failed ({proc.returncode}): {' '.join(args)}\n"
            f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc


def gh_json(args: list[str]) -> Any:
    return json.loads(run(args).stdout)


def story_body(summary: str, ac: list[str], tasks: list[str], note: str = "") -> str:
    ac_lines = "\n".join(f"- [ ] {item}" for item in ac)
    task_lines = "\n".join(f"- {item}" for item in tasks)
    return f"""## 用户故事
{summary}

## 验收标准
{ac_lines}

## 任务
{task_lines}

## 备注
{note or "无"}

## 追踪规则
- 任务 Issue 正文必须写 `Parent story: #<本 Issue>`。
- 提交/PR 必须引用任务 Issue；进入 `In Review` 后，只有人工 Review 通过才能 `Done`。
"""


def task_body(goal: str, ac: list[str], notes: str = "") -> str:
    ac_lines = "\n".join(f"- [ ] {item}" for item in ac)
    return f"""## 目标
{goal}

## 验收标准
{ac_lines}

## 依赖/备注
{notes or "无"}

## 追踪
- Parent story: %%PARENT%%
- 提交信息格式：`type(scope): summary (#本Issue)`
- 完成流程：Ready → In Progress → In Review → 人工 Review 通过 → Done
"""


def spike_body(goal: str, method: list[str], pass_criteria: list[str], fallback: str) -> str:
    method_lines = "\n".join(f"1. {item}" for item in method)
    pass_lines = "\n".join(f"- [ ] {item}" for item in pass_criteria)
    return f"""## 目标
{goal}

## 方法
{method_lines}

## 通过标准
{pass_lines}

## 失败/降级方案
{fallback}

## 交付物
- [ ] 验证记录（数据、截图/音频、耗时、结论）
- [ ] 更新相关文档
- [ ] 在 Issue 评论中给出 Go/No-Go 结论

## 追踪
- 提交信息格式：`spike(scope): summary (#本Issue)`
- 完成流程：Ready → In Progress → In Review → 人工 Review 通过 → Done
"""


SPIKES: list[dict[str, Any]] = [
    {
        "key": "S0-01",
        "title": "S0-01 本机语音 + EdgeTTS 评估",
        "labels": ["type:spike", "priority:P0", "area:tts"],
        "body": spike_body(
            "确定默认儿童化语音方案：本机 Tingting 离线方案 vs EdgeTTS 预生成方案；确定音色、语速、音高与缓存策略。",
            [
                "检查本机 `say -v '?'` 可用中文音色（Tingting/Meijia/Sinji；角色音色是否已下载）。",
                "用 Tingting + `[[pbas 48/50]]`、`pitchMultiplier 1.15` 生成 10 个词样本，测量 F0/时长。",
                "在隔离的 conda 环境（名称 YuwenDictation）安装 `edge-tts`，列出中文音色，生成 10 个词样本（需联网）。",
                "孩子/家长盲听：清晰度、亲切度、是否卡通化；记录偏好。",
                "确认 EdgeTTS 仅用于“预生成缓存”，听写运行时离线播放；记录许可证/服务条款风险。",
            ],
            [
                "清晰度 ≥ 9/10；音色可接受，不刺耳。",
                "选定默认 profile（本地/EdgeTTS）与备选 profile。",
                "缓存 WAV 可在断网时正常播放。",
                "文档记录音色、语速、音高、F0、许可证注意事项。",
            ],
            "默认 Tingting + 音高 1.15–1.2；EdgeTTS 仅作为可选预生成；Beezee TTS 留待后续评估。",
        ),
    },
    {
        "key": "S0-02",
        "title": "S0-02 网络打印测试（HP M132snw）",
        "labels": ["type:spike", "priority:P0", "area:print"],
        "body": spike_body(
            "验证从程序向 HP LaserJet MFP M132snw（192.168.50.40）打印 A4 听写纸/校准页的可行性。",
            [
                "用 Qt PrintSupport 或 CUPS 队列打印 3 页 A4 测试页（100% 缩放）。",
                "打印校准页：100mm 标尺、田字格、四角 ArUco 标记、会话码。",
                "检查是否裁切/缩放/拉伸；用 OpenCV 检测四角标记。",
                "验证打印机离线/缺纸/失败时的错误提示与 PDF 兜底。",
            ],
            [
                "一次打印成功率 ≥ 95%（3 页测试）。",
                "四角标记完整可检测；格线不变形。",
                "失败时可导出 PDF 并重试/换打印机。",
                "记录打印耗时、设置项、CUPS 队列配置方式。",
            ],
            "改用系统打印对话框 + PDF 导出；或调整 CUPS 队列/驱动；不直接向 IPP 提交 PDF（打印机不支持）。",
        ),
    },
    {
        "key": "S0-03",
        "title": "S0-03 摄像头枚举/拍照/导入",
        "labels": ["type:spike", "priority:P0", "area:vision", "area:build"],
        "body": spike_body(
            "验证 Qt 6 Multimedia 在 macOS 上枚举/选择摄像头、预览、拍照，以及 JPG/PNG/HEIC 导入。",
            [
                "用 `QMediaDevices::videoInputs()` 列出 FaceTime HD、iPhone 连续互通、桌面视角。",
                "实现最小预览 + QImageCapture 拍照 + 重拍。",
                "测试 JPG/PNG/HEIC 导入（macOS ImageIO 转换 HEIC）。",
                "测试摄像头权限拒绝/无设备时的引导与降级。",
            ],
            [
                "设备列表正确显示并可选。",
                "拍照清晰、可重拍；导入成功。",
                "权限/设备异常有可操作提示。",
                "接口可被 Windows 实现复用。",
            ],
            "改用 OpenCV VideoCapture；HEIC 用 ImageIO/Qt 转换；无摄像头时仅支持导入。",
        ),
    },
    {
        "key": "S0-04",
        "title": "S0-04 ArUco 格纸校正与切格",
        "labels": ["type:spike", "priority:P0", "area:vision", "area:print"],
        "body": spike_body(
            "验证听写格纸的四角 ArUco 检测、透视校正、固定网格切格与可视化预览。",
            [
                "设计 A4 3×5 格纸（四角 DICT_4X4_50 标记、编号、田字格）。",
                "打印/拍照 5 页 × 4 种光照，检测标记并计算单应矩阵。",
                "透视校正后按格数切格，输出每格裁剪图。",
                "测试缺角/反光/倾斜/手机拍摄的失败提示与手动四角调整。",
            ],
            [
                "20 张样本校正成功率 ≥ 95%。",
                "切格错位率 < 2%。",
                "失败时可重拍/手动调整，不静默继续。",
                "每格裁剪图可交给 OCR/模型。",
            ],
            "改进定位标记/版式；增加拍摄引导；提供手动四角；普通纸整页识别仅作降级。",
        ),
    },
    {
        "key": "S0-05",
        "title": "S0-05 手写识别基准（Vision / 4B / 8B）",
        "labels": ["type:spike", "priority:P0", "area:vision"],
        "body": spike_body(
            "用真实小学生手写样本比较 Apple Vision、Qwen3-VL-4B、Qwen3-VL-8B 的准确率、耗时、显存与稳定性，确定“先快后准”参数。",
            [
                "收集 ≥ 20 个 2–4 字词语的真实手写样本（脱敏）。",
                "实现最小识别脚本：每格裁剪图 + 期望词，输出 text/confidence。",
                "对比 Vision / 4B / 8B（Q4 + mmproj，llama.cpp，Metal/CPU）的准确率与耗时。",
                "测试低置信/循环/乱码/超时的降级路径。",
                "确定快速路径与精准复核的触发条件。",
            ],
            [
                "清晰书写一致率 ≥ 90%；不确定项必须标出。",
                "单页 ≤ 120s（8B）/ ≤ 90s（4B），可取消。",
                "不把不确定项判错。",
                "记录模型版本、参数、显存、耗时、失败样本。",
            ],
            "默认 4B + Vision；8B 仅后台复核；仍不达标则评估 PaddleOCR-VL-0.9B；所有不确定项人工确认。",
        ),
    },
    {
        "key": "S0-06",
        "title": "S0-06 方块探险者游戏壳原型",
        "labels": ["type:spike", "priority:P0", "area:game", "area:ui"],
        "body": spike_body(
            "做一个可点击的“方块探险者”游戏壳：地图、任务简报、听写入口占位、三星/XP/能量币结算、基础音效。验证孩子是否愿意再玩一关、家长是否觉得不过度刺激。",
            [
                "5 区域/21 关地图（第一单元可玩，其余占位/锁定）。",
                "任务简报页展示 C++ 词语数组与“运行”按钮（占位）。",
                "结算页展示三星、XP、能量币、连击、具体表扬/建议。",
                "加入 2–3 个 CC0 音效与 1 段低音量 BGM；支持静音/专注模式。",
                "孩子试玩 5–10 分钟，家长观察并记录反馈。",
            ],
            [
                "孩子愿意再玩一关；能说出一条喜欢的点。",
                "家长认为不过度刺激、无暴力/付费/抽卡。",
                "方块探险者主题一致，文字/按钮可读。",
                "所有音频/美术来源可追溯（CC0/原创）。",
            ],
            "降低动效/音量；提供简约模式；调整奖励节奏；不复制商业游戏素材/名称/Logo。",
        ),
    },
    {
        "key": "S0-07",
        "title": "S0-07 端到端时延与离线核查",
        "labels": ["type:spike", "priority:P0", "area:build"],
        "body": spike_body(
            "跑通“选关 → 任务简报 → 运行 → 10 词听写 → 手动勾错词 → 结算”的最小链路，测量时延并确认运行时无外网请求。",
            [
                "串联已完成的语音/UI/游戏壳原型。",
                "记录启动、首词、每词、结算耗时。",
                "用 `lsof`/代理/防火墙监控外网连接。",
                "验证断网时（EdgeTTS 缓存已存在）可正常听写。",
            ],
            [
                "全流程 ≤ 10 分钟；无崩溃。",
                "运行时无外网连接（EdgeTTS 仅预生成）。",
                "断网可完成听写与结算。",
                "记录瓶颈与优化项。",
            ],
            "优化音频缓存/UI 卡顿；移除联网代码；明确 EdgeTTS 仅离线缓存使用。",
        ),
    },
    {
        "key": "S0-08",
        "title": "S0-08 跨平台构建骨架（macOS 先行，Windows 预留）",
        "labels": ["type:spike", "priority:P1", "area:build"],
        "body": spike_body(
            "建立 CMake + Qt/OpenCV/llama.cpp 的最小跨平台骨架，macOS 可构建，Windows 预留平台接口与 CMake 预设。",
            [
                "设计 `platform/` 接口：TTS、Camera、Printer、Paths。",
                "CMake 条件编译 macOS/Windows；Qt/OpenCV 可选依赖。",
                "添加 `macos-debug/release` 预设；Windows 预设占位。",
                "编写 README 环境准备与 CLion 打开步骤。",
            ],
            [
                "macOS 可 configure/build 最小应用。",
                "业务层不直接调用平台 API。",
                "Windows 预留清晰，不阻塞当前开发。",
                "依赖版本与安装方式写入 README。",
            ],
            "先只做 macOS；Windows 放 MVP-2/后续；保持接口不散落。",
        ),
    },
    {
        "key": "S0-09",
        "title": "S0-09 数据/需求/架构复核",
        "labels": ["type:spike", "priority:P0", "area:data", "area:docs"],
        "body": spike_body(
            "复核主表 220 词与易错表 220 词的关联、字段、边界情况，并把 MVP-1 的故事/任务映射固化到文档。",
            [
                "校验主表/易错表词数、词条、unit/section 对齐；输出差异报告。",
                "确认 `lesson_num`/`lesson_no` 兼容、空词/重复词/缺字段处理。",
                "确认 `analysis`/`explanation` 空值回退策略。",
                "生成 `docs/github-issue-map.md` 与 MVP-1 任务映射。",
            ],
            [
                "220/220 对齐；无静默丢词。",
                "异常数据有明确提示与测试用例。",
                "故事/任务/Issue 映射可追溯。",
                "文档更新并有评审记录。",
            ],
            "修正加载器/数据；若教材版本不一致，先支持现有 220 词并标记待补全。",
        ),
    },
]


STORIES: list[dict[str, Any]] = [
    {
        "key": "US-M1-01",
        "title": "US-M1-01 关卡地图与进度",
        "labels": ["type:story", "priority:P0", "area:game", "area:ui"],
        "body": story_body(
            "作为孩子，我想在“方块探险者”地图上选择单元/课，并看到星星、锁定与进度，以便知道今天闯哪一关。",
            [
                "Given 首次启动，Then 显示 5 个区域/21 个关卡，第一关解锁，其余显示解锁条件。",
                "Given 获得星星，Then 地图节点与总星星即时更新。",
                "Given 上次玩到某关，Then 记住进度并高亮下一关。",
                "Given 任意状态，Then 不出现“失败/淘汰/你不行”等措辞。",
                "Given 色盲/简约模式，Then 关卡状态仍可区分。",
            ],
            ["T-M1-004"],
        ),
    },
    {
        "key": "US-M1-02",
        "title": "US-M1-02 数据加载与校验",
        "labels": ["type:story", "priority:P0", "area:data"],
        "body": story_body(
            "作为家长，我希望程序可靠加载主表与易错表并给出清晰错误提示，以便数据异常时不崩溃、不丢词。",
            [
                "Given 主表与易错表各 220 词，Then 按 `word` 关联，差异可报告。",
                "Given `lesson_num` 或 `lesson_no`，Then 都能识别并内部统一。",
                "Given 重复词/空词/缺字段/类型错误，Then 跳过非法项并汇总提示，不崩溃。",
                "Given `explanation` 为空，Then 回退到 `analysis`。",
            ],
            ["T-M1-002"],
        ),
    },
    {
        "key": "US-M1-03",
        "title": "US-M1-03 C++ 任务简报",
        "labels": ["type:story", "priority:P0", "area:ui"],
        "body": story_body(
            "作为孩子，我想看到包含听写词语的 C++ 数组代码，以便感觉自己正在执行一个真正的任务。",
            [
                "Given 选中第 1 课 11 个词，Then 代码区显示包含这 11 个词的 `std::vector<std::string>`。",
                "Given 代码已展示，Then 有行号、语法高亮、可复制，词序与听写一致。",
                "Given 特殊字符，Then 生成合法 C++ 转义。",
                "Given 听写进行中，Then 当前词对应代码行高亮，完成后打勾。",
                "Given 简约模式，Then 代码区可折叠/隐藏。",
            ],
            ["T-M1-005"],
        ),
    },
    {
        "key": "US-M1-04",
        "title": "US-M1-04 “运行”开始任务",
        "labels": ["type:story", "priority:P0", "area:ui", "area:game"],
        "body": story_body(
            "作为孩子，我想点击“运行”就开始听写，以便不被复杂操作打断；我知道这不是编译代码，而是开始任务。",
            [
                "Given 任务简报已展示，When 点击“运行”，Then 播放开始音效/语音并进入听写，不编译代码。",
                "Given 点击“运行”，Then 1.5 秒内进入第一个词，不出现编译器/终端窗口。",
                "Given 未打印听写纸，Then 允许“先听写，后打印”，不阻断。",
                "Given 异常/取消，Then 状态机可回到地图，不丢进度。",
            ],
            ["T-M1-006"],
        ),
    },
    {
        "key": "US-M1-05",
        "title": "US-M1-05 儿童语音听写（本地 + EdgeTTS 可选）",
        "labels": ["type:story", "priority:P0", "area:tts"],
        "body": story_body(
            "作为孩子，我想听到亲切的儿童化中文读音（每个词两遍），以便听清并写下；家长可选择本机 Tingting 或 EdgeTTS 预生成的音色。",
            [
                "Given 开始听写，Then 中文儿童化音色，读两遍，两遍间隔 ≥ 1.5s。",
                "Given 本地 Tingting 方案，Then 断网可正常播放。",
                "Given EdgeTTS 预生成缓存，Then 断网可播放；缓存缺失时回退到本地音色。",
                "Given 缓存命中，Then 重播 < 300ms；首次生成 < 1.5s（本地）。",
                "Given 孩子/家长盲听 10 个词，Then 清晰度 ≥ 9/10，音色可接受。",
                "Given 设置页，Then 可调语速、音高、重复次数、等待时间、音色 profile。",
            ],
            ["T-M1-007", "T-M1-008", "T-M1-018"],
        ),
    },
    {
        "key": "US-M1-06",
        "title": "US-M1-06 听写流程控制",
        "labels": ["type:story", "priority:P0", "area:ui"],
        "body": story_body(
            "作为孩子，我想暂停、重播、跳过并看到进度，以便按自己的节奏完成听写。",
            [
                "Given 听写中，When 等待时间结束，Then 自动进入下一词；进度显示“第 n / 共 m”。",
                "Given 听写中，When 点击暂停/继续，Then 语音与计时正确暂停/恢复。",
                "Given 听写中，When 点击跳过/上一个/重播，Then 状态正确，已记录结果不丢失。",
                "Given 关闭窗口，Then 弹出确认并保存草稿。",
                "Given 全流程，Then 不显示刺眼的秒数倒计时；支持空格/→/P 快捷键。",
            ],
            ["T-M1-009", "T-M1-010"],
        ),
    },
    {
        "key": "US-M1-07",
        "title": "US-M1-07 家长快速勾选错词",
        "labels": ["type:story", "priority:P0", "area:ui", "area:game"],
        "body": story_body(
            "作为家长，我想在听写后快速把每个词标为正确/错误/待确认，以便不拍照也能结算，并为拍照评分预留同一接口。",
            [
                "Given 听写完成，Then 显示本关词表，每词可一键标记正确/错误/待确认。",
                "Given 家长操作，Then 支持“全部正确”“只标错误”等快捷方式。",
                "Given 标记完成，Then 结果进入结算，正确率按“确认后结果”计算。",
                "Given 一次 10–13 词，Then 家长确认 ≤ 2 分钟。",
                "Given 未来拍照识别，Then 该确认界面可复用（识别结果预填）。",
            ],
            ["T-M1-011"],
        ),
    },
    {
        "key": "US-M1-08",
        "title": "US-M1-08 三星/XP/能量币/连击结算",
        "labels": ["type:story", "priority:P0", "area:game", "area:ui"],
        "body": story_body(
            "作为孩子，我想在结算看到三星、经验、能量币、连击和具体表扬，以便有闯关成就感。",
            [
                "Given 完成并确认，Then 至少 1 星；正确率 ≥80% → 2 星；≥90% 或较上次提升 ≥10% → 3 星。",
                "Given 有“待确认”未处理，Then 结算暂缓该项，不误判。",
                "Given 结算页，Then 显示 XP、能量币、最高连击、具体表扬、一个改进点。",
                "Given 正确率低，Then 不显示刺眼分数/红叉，提供“复习/再来一次/休息”。",
                "Given 重玩已 3 星关卡，Then XP 减半，防刷。",
            ],
            ["T-M1-012", "T-M1-013", "T-M1-003"],
        ),
    },
    {
        "key": "US-M1-09",
        "title": "US-M1-09 错词本与复听写",
        "labels": ["type:story", "priority:P0", "area:game", "area:data"],
        "body": story_body(
            "作为家长/孩子，我希望错词自动进入错词本，并在下次听写优先出现，以便真正掌握。",
            [
                "Given 一次听写完成，Then 错误/待确认（确认后）自动进入错词本。",
                "Given 错词本，Then 可按单元/课/错误次数筛选；可手动移除“已掌握”。",
                "Given 复听写，Then 默认 30% 错词 + 70% 新词；按 Leitner 1/3/7 天优先。",
                "Given 复听写完成，Then 更新 box 与下次复习日期；连续正确可升级/移出。",
                "Given 异常退出，Then 复习记录不丢失。",
            ],
            ["T-M1-014", "T-M1-015"],
        ),
    },
    {
        "key": "US-M1-10",
        "title": "US-M1-10 方块探险者主题与基础音频",
        "labels": ["type:story", "priority:P0", "area:ui", "area:tts", "area:game"],
        "body": story_body(
            "作为孩子，我想在“方块探险者”主题里闯关，并有原创/CC0 的音效与低音量 BGM，以便更有氛围但不被吵到。",
            [
                "Given 进入应用，Then 方块探险者配色、图标、字体、布局一致。",
                "Given 答对/连击/升级，Then 播放对应音效；音量可调、可静音。",
                "Given 听写中，Then BGM 自动压低或关闭（专注模式）。",
                "Given 家长设置，Then 无突然巨响、无恐怖/暴力音效。",
                "Given 分发版本，Then 所有音频/美术来源可追溯（CC0/原创），不含商业游戏素材。",
            ],
            ["T-M1-016", "T-M1-017"],
        ),
    },
    {
        "key": "US-M1-11",
        "title": "US-M1-11 CLion 构建、测试与文档",
        "labels": ["type:story", "priority:P0", "area:build", "area:github"],
        "body": story_body(
            "作为开发者，我希望用 CLion 一键构建运行，并有测试与文档，以便持续开发和人工 Review。",
            [
                "Given 打开项目，Then CMake 自动配置成功（首次需安装依赖脚本）。",
                "Given 构建完成，Then 从项目根目录正确找到 `data/`，无硬编码绝对路径。",
                "Given 核心规则（数据/评分/复习），Then 有单元测试；关键路径有集成测试。",
                "Given 每次变更，Then 更新 `docs/测试记录与覆盖率.md`。",
                "Given 新开发者，Then 按 README 可在 30 分钟内完成环境准备（不含模型下载）。",
                "Given 模型/构建产物/用户数据，Then 不提交到 git。",
            ],
            ["T-M1-001", "T-M1-019", "T-M1-020", "T-M1-021", "T-M1-022"],
        ),
    },
]


TASKS: list[dict[str, Any]] = [
    {
        "key": "T-M1-001",
        "title": "T-M1-001 初始化仓库与工程骨架",
        "parent": "US-M1-11",
        "labels": ["type:task", "priority:P0", "area:build", "area:github"],
        "body": task_body(
            "建立可被 CLion 打开/构建的最小工程骨架，并落地 GitHub 协作规范与看板。",
            [
                "`git clone` 后用 CLion 打开根目录可 CMake 配置。",
                "`cmake --preset macos-debug` + `cmake --build` 可生成可执行文件。",
                "包含 README、CONTRIBUTING、Issue/PR 模板、.gitignore。",
                "不提交模型、构建产物、用户数据。",
                "提交信息引用本 Issue。",
            ],
            "本任务只搭骨架，不实现听写功能。",
        ),
    },
    {
        "key": "T-M1-002",
        "title": "T-M1-002 数据模型与 JSON 加载/校验",
        "parent": "US-M1-02",
        "labels": ["type:task", "priority:P0", "area:data"],
        "body": task_body(
            "实现 Word/Unit/Section 领域模型，加载主表与易错表，按 word 关联，校验并报告异常。",
            [
                "主表 220 词 + 易错表 220 词可加载并关联。",
                "兼容 `lesson_num`/`lesson_no`；统一内部字段。",
                "重复/空词/缺字段/类型错误有明确错误与测试。",
                "`total_words` 与实际求和不一致时警告。",
                "`explanation` 为空时回退 `analysis`。",
                "单元测试覆盖正常/异常数据。",
            ],
        ),
    },
    {
        "key": "T-M1-003",
        "title": "T-M1-003 游戏档案与进度存储",
        "parent": "US-M1-08",
        "labels": ["type:task", "priority:P0", "area:data", "area:game"],
        "body": task_body(
            "实现本地游戏档案/学习进度存储：XP、等级、星星、能量币、解锁、词级统计；JSON 原子写入。",
            [
                "数据目录使用 `QStandardPaths`，不硬编码绝对路径。",
                "XP/星星/能量币/连击按规则持久化。",
                "写入采用 temp + rename，异常不损坏原文件。",
                "支持备份/恢复/重置（重置需确认）。",
                "单元测试覆盖读写与损坏恢复。",
            ],
        ),
    },
    {
        "key": "T-M1-004",
        "title": "T-M1-004 关卡地图 UI",
        "parent": "US-M1-01",
        "labels": ["type:task", "priority:P0", "area:ui", "area:game"],
        "body": task_body(
            "实现 5 区域/21 关的方块探险者地图：节点、星星、锁定、进度、下一关高亮。",
            [
                "第一关默认解锁；其余显示解锁条件。",
                "星星/进度从档案读取并即时更新。",
                "支持简约/列表视图；色盲友好。",
                "无“失败/淘汰”措辞；锁定状态不羞辱。",
                "UI 走查通过（孩子可独立找到下一关）。",
            ],
        ),
    },
    {
        "key": "T-M1-005",
        "title": "T-M1-005 C++ 任务简报生成与高亮",
        "parent": "US-M1-03",
        "labels": ["type:task", "priority:P0", "area:ui"],
        "body": task_body(
            "按所选关卡生成 `std::vector<std::string>` C++ 代码，提供行号、语法高亮、复制与当前词高亮。",
            [
                "词序与听写一致；特殊字符正确转义。",
                "行号/高亮/复制可用。",
                "听写时当前词行高亮，完成后打勾。",
                "简约模式可折叠/隐藏代码区。",
                "不编译、不执行代码。",
            ],
        ),
    },
    {
        "key": "T-M1-006",
        "title": "T-M1-006 运行按钮与任务状态机",
        "parent": "US-M1-04",
        "labels": ["type:task", "priority:P0", "area:ui", "area:game"],
        "body": task_body(
            "实现“运行”按钮：播放任务开始音效/语音，切换到听写状态；不编译代码。",
            [
                "点击后 1.5 秒内进入第一词。",
                "无编译器/终端窗口；不调用 clang。",
                "状态机 Ready→Running→Paused→... 可回地图。",
                "异常/取消可恢复；不丢已完成结果。",
                "与 `docs/03-游戏化设计.md` 的任务简报流程一致。",
            ],
        ),
    },
    {
        "key": "T-M1-007",
        "title": "T-M1-007 本地 TTS 后端（Tingting）",
        "parent": "US-M1-05",
        "labels": ["type:task", "priority:P0", "area:tts"],
        "body": task_body(
            "实现 macOS 本地 TTS：AVSpeechSynthesizer + Tingting，语速/音高可调，预生成 WAV 缓存并播放。",
            [
                "默认语速约 145、音高 1.15–1.2；每词读两遍。",
                "缓存键为 `(文本, 音色, 语速, 音高)`；命中 < 300ms。",
                "断网可播放；无外网请求。",
                "提供 `ITtsService` 接口，便于 Windows/EdgeTTS 实现。",
                "缓存目录可清理；失败有降级提示。",
            ],
        ),
    },
    {
        "key": "T-M1-008",
        "title": "T-M1-008 EdgeTTS 预生成工具",
        "parent": "US-M1-05",
        "labels": ["type:task", "priority:P1", "area:tts"],
        "body": task_body(
            "提供离线缓存用的 EdgeTTS 预生成脚本：在隔离 conda 环境生成 WAV，供程序离线播放；缺失时回退本地 TTS。",
            [
                "脚本可列出中文音色并生成选定词表。",
                "输出到程序缓存目录，含清单/版本/校验和。",
                "程序优先读取缓存；缺失/损坏回退 Tingting。",
                "文档说明 EdgeTTS 需联网生成、服务条款/许可证风险。",
                "运行时不调用 EdgeTTS/联网。",
            ],
            "EdgeTTS 不是本地引擎；仅作为“联网预生成、离线播放”的可选工具。",
        ),
    },
    {
        "key": "T-M1-009",
        "title": "T-M1-009 听写引擎（计时/控制/草稿）",
        "parent": "US-M1-06",
        "labels": ["type:task", "priority:P0", "area:game"],
        "body": task_body(
            "实现听写核心：倒计时、读两遍、等待、暂停/继续、跳过/上一个、重播、进度、草稿保存。",
            [
                "每词两遍 + 间隔 ≥1.5s；等待 6–10s 可调。",
                "暂停/继续/跳过/上一个/重播状态正确。",
                "异常退出保存草稿并可恢复。",
                "不显示秒数倒计时；进度清晰。",
                "单元测试覆盖状态转换。",
            ],
        ),
    },
    {
        "key": "T-M1-010",
        "title": "T-M1-010 听写页 UI",
        "parent": "US-M1-06",
        "labels": ["type:task", "priority:P0", "area:ui"],
        "body": task_body(
            "实现听写页：大字号进度、词编号、重播/暂停/跳过、柔和等待条、快捷键、专注模式。",
            [
                "大字号/高对比；重要按钮 ≥44pt。",
                "空格重播、→ 跳过、P 暂停。",
                "听写中 BGM 压低/关闭。",
                "不显示答案/拼音。",
                "简约模式可用。",
            ],
        ),
    },
    {
        "key": "T-M1-011",
        "title": "T-M1-011 家长勾错词 UI",
        "parent": "US-M1-07",
        "labels": ["type:task", "priority:P0", "area:ui", "area:game"],
        "body": task_body(
            "实现听写后的家长确认页：逐词标记正确/错误/待确认，一键完成，供结算使用。",
            [
                "每词三种状态；支持“全部正确/只标错误”。",
                "10–13 词确认 ≤2 分钟。",
                "结果写入会话，供评分/错词本使用。",
                "为未来 OCR 结果预留预填字段。",
                "界面文案不指责孩子。",
            ],
        ),
    },
    {
        "key": "T-M1-012",
        "title": "T-M1-012 结算规则引擎（三星/XP/能量币/连击）",
        "parent": "US-M1-08",
        "labels": ["type:task", "priority:P0", "area:game"],
        "body": task_body(
            "实现结算规则：三星、XP、能量币、连击、重玩减半、待确认处理；纯函数 + 单元测试。",
            [
                "三星规则与 `docs/03-游戏化设计.md` 一致。",
                "待确认不判错；确认后重算。",
                "重玩已 3 星关卡 XP 减半。",
                "使用提示不扣 XP。",
                "单元测试覆盖边界（0 词/全对/全错/部分确认）。",
            ],
        ),
    },
    {
        "key": "T-M1-013",
        "title": "T-M1-013 结算页 UI（方块探险者）",
        "parent": "US-M1-08",
        "labels": ["type:task", "priority:P0", "area:ui", "area:game"],
        "body": task_body(
            "实现方块探险者结算页：三星动画、XP、能量币、连击、掉落、具体表扬与一个改进点。",
            [
                "显示具体表扬（至少一条到字/结构）+ 一个可执行建议。",
                "无红叉/排名/贬低；低分有休息/复习入口。",
                "提供下一关/再来一次/看错词/回地图。",
                "音效/动画可静音/关闭。",
                "与结算规则引擎数据一致。",
            ],
        ),
    },
    {
        "key": "T-M1-014",
        "title": "T-M1-014 错词本与 Leitner 调度",
        "parent": "US-M1-09",
        "labels": ["type:task", "priority:P0", "area:data", "area:game"],
        "body": task_body(
            "实现错词本与 Leitner 1/3/7 天调度：收集、筛选、box 升级/移出、下次复习日期。",
            [
                "错误/待确认（确认后）进入错词本。",
                "按 1/3/7 天计算下次复习；连续正确升级。",
                "支持手动移除“已掌握”。",
                "数据持久化且异常不丢。",
                "单元测试覆盖时间边界。",
            ],
        ),
    },
    {
        "key": "T-M1-015",
        "title": "T-M1-015 复听写会话生成",
        "parent": "US-M1-09",
        "labels": ["type:task", "priority:P1", "area:game"],
        "body": task_body(
            "实现复听写会话：默认 30% 错词 + 70% 新词，按到期/错误次数优先，可调比例。",
            [
                "错词优先且去重；不足时用新词补齐。",
                "比例可配置（默认 30/70）。",
                "生成结果可预览/重排。",
                "与关卡/地图流程衔接。",
                "单元测试覆盖错词不足/全错词/无错词。",
            ],
        ),
    },
    {
        "key": "T-M1-016",
        "title": "T-M1-016 方块探险者主题",
        "parent": "US-M1-10",
        "labels": ["type:task", "priority:P0", "area:ui"],
        "body": task_body(
            "实现方块探险者主题：原创/CC0 的配色、图标、字体、布局、背景；可切换简约/高对比。",
            [
                "主题覆盖地图、简报、听写、结算、错词本。",
                "不使用商业游戏名称/Logo/贴图/角色。",
                "色盲友好；大字号；减少动态效果。",
                "所有素材许可证记录到 `assets/CREDITS.md`。",
                "皮肤只改外观，不影响功能/评分。",
            ],
        ),
    },
    {
        "key": "T-M1-017",
        "title": "T-M1-017 基础音频（CC0 BGM/SFX）",
        "parent": "US-M1-10",
        "labels": ["type:task", "priority:P0", "area:tts", "area:game"],
        "body": task_body(
            "接入原创/CC0 的 BGM 与音效：答对、连击、星星、升级、按钮；音量/静音/压低。",
            [
                "BGM 低音量；听写时自动压低/关闭。",
                "四路音量（总/BGM/音效/语音）可调；一键静音。",
                "无突然巨响、恐怖/暴力音效。",
                "音频来源/许可证记录；不使用商业游戏 OST。",
                "音频加载失败不影响核心流程。",
            ],
        ),
    },
    {
        "key": "T-M1-018",
        "title": "T-M1-018 设置页（语音/音量/主题/数据）",
        "parent": "US-M1-05",
        "labels": ["type:task", "priority:P1", "area:ui", "area:tts"],
        "body": task_body(
            "实现设置页：语速、音高、重复次数、等待时间、音色 profile、BGM/音效/语音音量、主题、数据目录、EdgeTTS 缓存开关。",
            [
                "设置即时生效并持久化。",
                "提供试听按钮（本地/EdgeTTS）。",
                "显示数据目录与清理入口。",
                "非法值有边界限制与提示。",
                "简约/专注模式开关。",
            ],
        ),
    },
    {
        "key": "T-M1-019",
        "title": "T-M1-019 首次启动向导",
        "parent": "US-M1-11",
        "labels": ["type:task", "priority:P1", "area:ui"],
        "body": task_body(
            "实现首次启动向导：数据校验、语音试听、隐私说明、数据目录；本期不包含摄像头/打印配置。",
            [
                "首次启动 3 步内完成。",
                "可试听 Tingting/EdgeTTS（若缓存可用）。",
                "明确离线/隐私说明；无遥测。",
                "可跳过并稍后在设置中修改。",
                "数据异常有可操作提示。",
            ],
        ),
    },
    {
        "key": "T-M1-020",
        "title": "T-M1-020 测试与测试记录",
        "parent": "US-M1-11",
        "labels": ["type:task", "priority:P0", "area:build"],
        "body": task_body(
            "建立测试基线：数据/评分/复习/存储单元测试，关键路径集成测试，手动走查，并更新测试记录。",
            [
                "核心规则单测覆盖；CI/本地可运行。",
                "关键路径（选关→听写→勾错词→结算→复习）集成测试。",
                "每次变更更新 `docs/测试记录与覆盖率.md`（日期、提交 SHA、变更、测试数）。",
                "测试不依赖网络/模型（使用桩/固定数据）。",
                "失败用例可复现。",
            ],
        ),
    },
    {
        "key": "T-M1-021",
        "title": "T-M1-021 CLion / CMake Presets / README",
        "parent": "US-M1-11",
        "labels": ["type:task", "priority:P0", "area:build"],
        "body": task_body(
            "完善 CLion/CMake 配置与 README：macOS debug/release 预设、依赖安装、运行工作目录、Windows 预留。",
            [
                "CLion 打开即配置；无需手写绝对路径。",
                "`cmake --preset macos-debug` 可构建。",
                "README 包含依赖、构建、运行、数据位置、常见问题。",
                "Windows 预设占位，不阻塞 macOS。",
                "不提交构建产物/模型。",
            ],
        ),
    },
    {
        "key": "T-M1-022",
        "title": "T-M1-022 离线核查",
        "parent": "US-M1-11",
        "labels": ["type:task", "priority:P0", "area:build"],
        "body": task_body(
            "核查 MVP-1 运行时无外网请求；EdgeTTS 仅用于预生成缓存；形成检查清单。",
            [
                "启动/听写/结算/复习全流程无外网连接。",
                "EdgeTTS 不可在运行时被调用；缓存缺失回退本地。",
                "日志不含隐私内容；无遥测。",
                "形成可重复的离线检查步骤。",
                "文档更新。",
            ],
        ),
    },
]


def list_existing_issues() -> dict[str, dict[str, Any]]:
    data = gh_json([
        "gh", "issue", "list", "--repo", REPO, "--state", "all",
        "--limit", "200", "--json", "number,title,url,id",
    ])
    return {item["title"]: item for item in data}


def create_issue(spec: dict[str, Any], milestone: str, body: str) -> dict[str, Any]:
    cmd = [
        "gh", "issue", "create", "--repo", REPO,
        "--title", spec["title"], "--body", body,
        "--milestone", milestone,
    ]
    for label in spec["labels"]:
        cmd += ["--label", label]
    out = run(cmd).stdout.strip()
    url = out.splitlines()[-1].strip()
    number = int(url.rstrip("/").split("/")[-1])
    return {"number": number, "title": spec["title"], "url": url, "id": None}


def project_items() -> dict[int, str]:
    query = (
        'query($projectId: ID!) { node(id: $projectId) { ... on ProjectV2 { '
        'items(first: 100) { nodes { id content { ... on Issue { number } } } } } } }'
    )
    data = gh_json([
        "gh", "api", "graphql",
        "-f", f"query={query}",
        "-f", f"projectId={PROJECT_ID}",
    ])
    mapping: dict[int, str] = {}
    for node in data["data"]["node"]["items"]["nodes"]:
        content = node.get("content") or {}
        number = content.get("number")
        if number:
            mapping[int(number)] = node["id"]
    return mapping


def add_to_project(url: str) -> str:
    data = gh_json([
        "gh", "project", "item-add", PROJECT_NUMBER,
        "--owner", OWNER, "--url", url, "--format", "json",
    ])
    return data["id"]


def set_single_select(item_id: str, field_id: str, option_id: str) -> None:
    run([
        "gh", "project", "item-edit",
        "--id", item_id,
        "--project-id", PROJECT_ID,
        "--field-id", field_id,
        "--single-select-option-id", option_id,
    ])


def main() -> int:
    existing = list_existing_issues()
    issue_map: dict[str, dict[str, Any]] = {}
    project_map = project_items()

    # 1) Stories first, so tasks can reference parent numbers.
    for spec in STORIES:
        if spec["title"] in existing:
            item = existing[spec["title"]]
            issue_map[spec["key"]] = {
                "number": item["number"],
                "title": item["title"],
                "url": item["url"],
                "id": item.get("id"),
            }
            print(f"exists story {spec['key']} #{item['number']}")
        else:
            item = create_issue(spec, MILESTONE_M1, spec["body"])
            issue_map[spec["key"]] = item
            print(f"created story {spec['key']} #{item['number']}")
        existing[spec["title"]] = issue_map[spec["key"]]

    # 2) Spikes
    for spec in SPIKES:
        if spec["title"] in existing:
            item = existing[spec["title"]]
            issue_map[spec["key"]] = {
                "number": item["number"],
                "title": item["title"],
                "url": item["url"],
                "id": item.get("id"),
            }
            print(f"exists spike {spec['key']} #{item['number']}")
        else:
            item = create_issue(spec, MILESTONE_S0, spec["body"])
            issue_map[spec["key"]] = item
            print(f"created spike {spec['key']} #{item['number']}")
        existing[spec["title"]] = issue_map[spec["key"]]

    # 3) Tasks, with parent number substitution.
    for spec in TASKS:
        parent = issue_map.get(spec["parent"], {})
        parent_ref = f"#{parent['number']}" if parent.get("number") else "（待补）"
        body = spec["body"].replace("%%PARENT%%", parent_ref)
        if spec["title"] in existing:
            item = existing[spec["title"]]
            issue_map[spec["key"]] = {
                "number": item["number"],
                "title": item["title"],
                "url": item["url"],
                "id": item.get("id"),
            }
            # Keep existing body but ensure parent reference.
            run(["gh", "issue", "edit", str(item["number"]), "--repo", REPO, "--body", body])
            print(f"exists task {spec['key']} #{item['number']} (body refreshed)")
        else:
            item = create_issue(spec, MILESTONE_M1, body)
            issue_map[spec["key"]] = item
            print(f"created task {spec['key']} #{item['number']}")
        existing[spec["title"]] = issue_map[spec["key"]]

    # 4) Add to project + set status/review.
    project_map = project_items()
    all_specs: list[tuple[str, dict[str, Any], str]] = []
    for spec in SPIKES:
        all_specs.append(("spike", spec, "Ready"))
    for spec in STORIES:
        all_specs.append(("story", spec, "Backlog"))
    for spec in TASKS:
        status = "In Progress" if spec["key"] == "T-M1-001" else "Backlog"
        all_specs.append(("task", spec, status))

    for kind, spec, status in all_specs:
        item = issue_map[spec["key"]]
        number = item["number"]
        item_id = project_map.get(number)
        if not item_id:
            item_id = add_to_project(item["url"])
            project_map[number] = item_id
        set_single_select(item_id, STATUS_FIELD, STATUS[status])
        set_single_select(item_id, REVIEW_FIELD, REVIEW["Pending"])
        print(f"project {spec['key']} #{number} -> {status} / Human Review Pending")

    # 5) Write mapping docs.
    os.makedirs("docs", exist_ok=True)
    mapping = {
        "repo": f"https://github.com/{REPO}",
        "project": f"https://github.com/users/{OWNER}/projects/{PROJECT_NUMBER}",
        "milestones": {
            "S0": MILESTONE_S0,
            "M1": MILESTONE_M1,
        },
        "issues": issue_map,
    }
    with open("docs/github-issue-map.json", "w", encoding="utf-8") as f:
        json.dump(mapping, f, ensure_ascii=False, indent=2)

    lines = [
        "# GitHub Issue 映射（自动生成）",
        "",
        f"- Repo: {mapping['repo']}",
        f"- Project: {mapping['project']}",
        "",
        "| Key | Issue | 标题 |",
        "|---|---|---|",
    ]
    for key, item in issue_map.items():
        lines.append(f"| {key} | [#{item['number']}]({item['url']}) | {item['title']} |")
    with open("docs/github-issue-map.md", "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")

    print(f"\nDone. {len(issue_map)} issues mapped.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
