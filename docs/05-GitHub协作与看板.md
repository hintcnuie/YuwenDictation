# GitHub 协作与看板规则

| 项目 | 内容 |
|---|---|
| 仓库 | https://github.com/hintcnuie/YuwenDictation（private） |
| 看板 | https://github.com/users/hintcnuie/projects/2 |
| 看板视图 | `Kanban`（Board；需一次性在 UI 中设置 `Group by → Status`） |
| 人工 Review 视图 | `Human Review Queue`（Board；过滤 `status:"In Review"`） |
| 里程碑 | Sprint 0 — 技术验证 / MVP-1 — 听写闯关核心 / MVP-2 — 拍照评分 |

> **一次性设置（API 限制）**：GitHub Projects 的公开 API 不支持写入看板分组。`Kanban` 视图已创建；首次打开后，在视图右上角点击 `Group by → Status`，即可显示 Backlog / Ready / In Progress / In Review / Done / Blocked 列。之后无需再设置。

---

## 1. 看板列（Status）

| 列 | 含义 | 进入条件 | 谁移动 |
|---|---|---|---|
| `Backlog` | 已录入，未排期 | Issue 创建 | 维护者 |
| `Ready` | 可以开始 | 依赖满足、验收标准清晰 | 维护者 |
| `In Progress` | 正在做 | 已建分支、开始实现 | 执行者 |
| `In Review` | 等待人工 Review | 提交/PR 完成、测试通过 | 执行者 |
| `Done` | **真正完成** | 人工 Review 通过（`Human Review = Approved`） | Reviewer |
| `Blocked` | 阻塞 | 依赖/外部问题 | 执行者/维护者 |

> 只有 Reviewer 可以把任务从 `In Review` 移到 `Done`。自动测试通过不等于完成。

## 2. 人工 Review 字段

看板中新增 `Human Review`（Single select）：

- `Pending`：等待 Review；
- `Approved`：通过，可进入 `Done`；
- `Changes Requested`：需修改，退回 `In Progress`。

Review 时至少检查：

- [ ] 验收标准逐条满足；
- [ ] 错误路径/空数据/取消/断网有处理；
- [ ] 无外网请求（EdgeTTS 仅预生成）；
- [ ] 测试通过，测试记录更新；
- [ ] 文案/音效/视觉符合儿童安全规则；
- [ ] 素材许可证已记录；
- [ ] 提交/PR 引用 Issue。

## 3. Issue、分支、提交、PR 的追溯链

```text
User Story (US-M1-xx)
  └─ Task Issue (T-M1-xxx)   ← 正文写 Parent story: #<story>
      └─ Branch (feat/<issue#>-slug)
          └─ Commit (type(scope): summary (#issue))
              └─ PR (Closes #issue)
                  └─ In Review → Human Review Approved → Done
```

### 3.1 分支命名

```text
feat/<issue#>-short-slug
spike/<issue#>-short-slug
fix/<issue#>-short-slug
docs/<issue#>-short-slug
chore/<issue#>-short-slug
```

### 3.2 提交信息

```text
feat(data): load and validate word tables (#22)
fix(tts): fall back to local voice when cache is missing (#27)
spike(vision): benchmark Vision vs Qwen3-VL (#17)
docs(mvp): add MVP-1 story map (#12)
chore(repo): bootstrap project skeleton (#1)
```

### 3.3 PR

- 标题：`type(scope): summary (#issue)`；
- 描述：填写 `.github/PULL_REQUEST_TEMPLATE.md`，写 `Closes #<task>`；
- 完成后把任务移到 `In Review`，`Human Review = Pending`；
- Reviewer 通过后：`Human Review = Approved` → 任务 `Done` → 合并 PR。

## 4. 标签

| 标签 | 用途 |
|---|---|
| `type:epic` | 大目标（可选） |
| `type:story` | 用户故事 |
| `type:task` | 开发任务 |
| `type:spike` | 技术验证 |
| `type:bug` | 缺陷 |
| `type:docs` | 文档 |
| `priority:P0` | 必须完成 |
| `priority:P1` | 重要但可后置 |
| `area:data` | 数据/进度 |
| `area:ui` | 界面/主题/交互 |
| `area:tts` | 语音/音频 |
| `area:game` | 游戏化/关卡/积分 |
| `area:build` | 构建/CMake/测试 |
| `area:github` | 工程流程 |
| `area:vision` | 拍照/OCR/视觉模型 |
| `area:print` | 听写纸/打印 |

## 5. 里程碑

| 里程碑 | 内容 | 当前状态 |
|---|---|---|
| Sprint 0 — 技术验证 | 9 个 Spike，Go/No-Go 门槛 | Ready |
| MVP-1 — 听写闯关核心 | 11 故事 + 22 任务 | Backlog；T-M1-001 In Progress |
| MVP-2 — 拍照评分 | 打印/摄像头/识别/确认 | 规划 |

## 6. 当前看板状态（2026-11-29）

- Sprint 0：S0-01..S0-09 全部 `Ready`。
- MVP-1：US-M1-01..US-M1-11 `Backlog`；任务 `Backlog`。
- `T-M1-001`：仓库/工程骨架/看板/文档已建立，等待人工 Review。
- 人工 Review 后：把 `T-M1-001` 的 `Human Review` 设为 `Approved`，Status 移到 `Done`；然后开始 S0-01 与 T-M1-002。

## 7. 日常操作

### 开始一个任务

1. 确认 Issue 为 `Ready`、依赖已满足；
2. 把 Issue 移到 `In Progress`；
3. 从 `main` 建分支 `feat/<issue#>-slug`；
4. 实现并测试；
5. 提交信息引用 Issue。

### 提交 Review

1. 推送分支，开 PR（`Closes #issue`）；
2. 填写测试证据、离线检查、儿童安全/素材检查；
3. 把 Issue 移到 `In Review`，`Human Review = Pending`。

### 人工 Review

1. 按清单逐项检查；
2. 通过：`Human Review = Approved`，Issue 移到 `Done`，合并 PR；
3. 不通过：`Changes Requested`，Issue 退回 `In Progress`，写明原因。

## 8. 注意

- 运行时离线是硬约束；EdgeTTS 仅用于预生成缓存。
- 不提交模型、构建产物、用户数据。
- 不复制商业游戏素材/名称/Logo/音效；参考的是玩法节奏与氛围。
- 儿童安全文案与音效需要人工走查；不确定时先做“简约模式”。
