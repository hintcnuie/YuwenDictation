# 贡献与协作规则

本项目为私有仓库，但流程按团队标准执行：**Issue 驱动、看板追踪、人工 Review 后才算完成**。

- 仓库：https://github.com/hintcnuie/YuwenDictation
- 看板：https://github.com/users/hintcnuie/projects/2
- MVP-1 任务：`docs/04-MVP1-用户故事与任务分解.md`
- Issue 映射：`docs/github-issue-map.md`

## 1. 黄金规则

1. **每个变更必须有 Issue**：功能、修复、文档、Spike 都要先有 Issue。
2. **提交/PR 必须引用 Issue**：提交信息带 `(#123)`；PR 描述写 `Closes #123`。
3. **任务只在人工 Review 后完成**：`In Review` → 人工 Review → `Human Review = Approved` → `Done`。
4. **运行时离线**：不得在听写/结算/复习路径引入外网请求；EdgeTTS 仅允许在“预生成缓存”脚本中使用。
5. **儿童安全优先**：文案、音效、视觉不得出现贬低、暴力、恐怖、赌博、广告、内购、抽卡、在线排名。
6. **素材可追溯**：音频/美术/字体必须原创或 CC0/可再分发，记录到 `assets/CREDITS.md`。
7. **测试与记录同步**：核心规则有测试；每次变更更新 `docs/测试记录与覆盖率.md`。

## 2. Issue 优先

- 新需求 → 使用 `User Story` 模板；技术验证 → `Spike`；实现工作 → `Task`；缺陷 → `Bug`。
- 任务 Issue 正文必须写 `Parent story: #<故事编号>`。
- 开始任务时：
  1. 把 Issue 移到 `In Progress`；
  2. 从 `main` 建分支；
  3. 完成后开 PR，把 Issue 移到 `In Review`，`Human Review = Pending`。
- 人工 Review 通过：
  1. `Human Review = Approved`；
  2. Issue 移到 `Done`；
  3. 合并 PR（如尚未合并）。

## 3. 分支与提交

分支命名：

```text
feat/<issue#>-short-slug
spike/<issue#>-short-slug
fix/<issue#>-short-slug
docs/<issue#>-short-slug
chore/<issue#>-short-slug
```

提交信息（Conventional Commits + Issue）：

```text
feat(data): load and validate word tables (#22)
fix(tts): fall back to local voice when cache is missing (#27)
spike(vision): benchmark Vision vs Qwen3-VL (#17)
docs(mvp): add MVP-1 story map (#12)
chore(repo): bootstrap project skeleton (#1)
```

- 一个提交尽量只做一件事；不要提交模型、构建产物、用户数据。
- 不直接在 `main` 上开发；初始 bootstrap 提交除外。

## 4. 看板状态与人工 Review

看板列（GitHub Project Status）：

| 状态 | 含义 | 谁移动 |
|---|---|---|
| `Backlog` | 已录入，未排期 | 维护者 |
| `Ready` | 可以开始（依赖已满足） | 维护者 |
| `In Progress` | 正在做 | 执行者 |
| `In Review` | 提交/PR 已完成，等待人工 Review | 执行者 |
| `Done` | **人工 Review 通过** | Reviewer |
| `Blocked` | 被依赖/外部问题阻塞 | 执行者/维护者 |

人工 Review 字段（`Human Review`）：

- `Pending`：等待 Review；
- `Approved`：通过，可进入 `Done`；
- `Changes Requested`：需修改，退回 `In Progress`。

**只有 Reviewer 可以把任务从 `In Review` 移到 `Done`。** 自动测试通过不等于完成。

Review 检查清单：

- [ ] 验收标准逐条满足；
- [ ] 错误路径/空数据/取消/断网有处理；
- [ ] 无外网请求（EdgeTTS 仅预生成）；
- [ ] 测试通过，`docs/测试记录与覆盖率.md` 已更新；
- [ ] 文案/音效/视觉符合儿童安全规则；
- [ ] 素材许可证已记录；
- [ ] 提交信息引用 Issue。

## 5. 测试与记录

- 单元测试覆盖：数据校验、评分/三星、Leitner 调度、存档读写。
- 集成测试覆盖：选关 → 听写 → 勾错词 → 结算 → 复习（使用固定数据/TTS 桩，不依赖网络/模型）。
- 每次变更更新 `docs/测试记录与覆盖率.md`：日期、提交 SHA、变更说明、测试数变化、覆盖率（如适用）。

## 6. 离线与隐私

- 运行时禁止外网请求；本地模型服务仅绑定 `127.0.0.1`。
- 不引入遥测/崩溃上报/云同步。
- 照片、成绩、语音只存本机；图片默认保留，支持手动删除。
- EdgeTTS 仅作为“联网预生成、离线播放”的可选工具，需在文档中说明联网与许可证风险。

## 7. 儿童安全与内容

- 不使用“笨蛋/真差/又错了/别人都会”等表达；错误反馈用“再练一次/可以变强的字”。
- 不出现红叉满屏、排名、倒计时压迫、损失厌恶、强迫签到。
- 不参考/复制商业游戏的名称、Logo、素材、音效；只参考玩法节奏与氛围。
- 音效无突然巨响；BGM 听写时压低/关闭；支持静音/简约模式。

## 8. 当前 Sprint

- Sprint 0：音色/EdgeTTS、打印、摄像头、ArUco、识别基准、游戏壳、离线核查。
- MVP-1：地图 → C++ 任务简报 → 运行 → 听写 → 家长勾错词 → 三星结算 → 错词复习。

任务与验收标准见 `docs/04-MVP1-用户故事与任务分解.md`。
