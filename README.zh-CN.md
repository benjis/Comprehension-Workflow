# Comprehension Workflow

[English](README.md) · **简体中文**

**一套为工程师打造的、以“人类可理解性（Comprehension）”为第一原则的 AI 编码工作流。**

AI 编码代理可以在几分钟内生成上千行代码，却可能让你花几小时去弄清它到底改了什么、为什么这么改、它偷偷做了哪些假设、以及生成的测试到底有没有测到点子上，生成的代码是如何工作的。

**Comprehension Workflow (CW)** 用 **4 个独立、零运行时依赖的技能 Skill**（`cw-design`、`cw-build`、`cw-walkthrough`、`cw-learn`）解决这个痛点。它始终把可理解性放在第一位，只专注打通**设计（Design） → 实现（Build） → 导读（Walkthrough） + 学习（Learn）** 的小闭环，不强行打包需求发现或项目管理等相关技能和工作流，让现有工作流越用越贴合你的工程和设计习惯。

**前置条件：** Git 与 **Node.js 18+**（零运行时第三方依赖）。

---

## 工作流闭环

```mermaid
flowchart LR
    design["cw-design<br/>对齐 1.5 屏清晰设计"] --> build["cw-build<br/>自治 TDD 与<br/>独立对抗验证"]
    build --> walkthrough["cw-walkthrough<br/>纯只读分层<br/>代码导读"]
    design -.-> learn["cw-learn<br/>沉淀你的个人<br/>工程审美与偏好"]
    build -.-> learn
    walkthrough -.-> learn
```

### 1. `cw-design` — 评审一页清晰设计，权衡真正对人类有意义的设计取舍
告别走过场式的冗长设计审查流程，生成一份对人与 AI 都高信噪比的设计稿。
- **准入把关与 5 节因果顺序（~1.5 屏可读）**：先拦截过大切片或缺失核心行为的需求，再按“外部契约 → 业务规则 → 前提取舍 → 内部架构”顺序组织 `目标与范围`、`用法`、`核心业务逻辑`、`前提与关键取舍` 与 `架构与数据`（`影响范围` 拆分为 `Touch / Modify` 与 `Prune / Retire`）。
- **防过度设计与核心交付物可见**：落实单调用方抽象禁令（Single-Caller Ban）、拒绝推测性配置项并主动清理相邻死代码；核心业务、Prompt/模板与用户可见文案始终留在可见正文，次要机械细节折叠进 `<details>Agent Guardrails</details>`。
- **随时修改设计稿或提供反馈**：批准前你可以直接在编辑器里修改设计稿，也可给出修改建议（Feedback），让代理原地修订。

### 2. `cw-build` — 放手跑 TDD、Blast Radius 门禁与 1+1 干净上下文审查
设计一旦对齐，剩下的实现与核验交给 AI 代理按纪律自动推进。
- **契约驱动 TDD 与工程纪律**：执行双层 TDD（仅在数学/计费、解析往返、状态机场景条件触发 PBT），遇业务盲区立即停手上报人类、连续失败 3 轮触发重试熔断，并在 commit 后立即运行零依赖 `check_blast_radius.mjs` 越界门禁。
- **1+1 干净上下文隔离验证（支持跨模型对抗审查）**：由唯一 1 个全新空白上下文的只读子 Agent（或通过 `CW_VERIFIER_CMD` 接入外部无头 CLI）审查 `git diff`，专抓**契约违背**、**测试作弊**、**范围蔓延/静默退化**、**Single-Caller Ban 违背**与 **`Prune / Retire` 漏删**（带防硬挑刺校准），判 PASS 时同一次回复直接产出竣工稿。
- **瘦身全双语 `build-design.md`**：彻底剥离施工期 `Agent Guardrails`，提供全双语顶层标题（`结构偏差`、`验证与覆盖` 分组 1-to-1 清单、🟢 Added / 🟡 Modified / 🔴 Pruned `交付文件`）。

### 3. `cw-walkthrough` — 代码优先、原地折叠零跳跃导读（Inline Peek）
实现阶段结束后，无需在十几个文件间来回跳转，直接看清真实代码是如何工作的。
- **代码优先 + 原地折叠（Zero-Jump Inline Peek）**：不重复 `build-design.md` 的摘要、也不先藏代码讲大白话；直接展示入口真实源码（仅跨 ≥2 文件时在顶部放 3–5 行导航调用链），遇到关键子调用时在调用行正下方原地插入默认折叠的 `<details>↳ Peek ...</details>` 真实源码块，跳过一眼即懂的单行辅助函数。
- **高信噪比行内标注白名单**：严禁解释直白代码，仅标注真实测试数据变形（`// ↳`）、隐性逻辑与反事实检验（`// !`）以及按需开启的跨语言语法桥接（`// [TargetLang→FamiliarLang]`），结尾提供针对性的 `Step Into` 深挖入口。
- **不改你一行代码，随处可用**：全程绝对只读。既能在 CW 流程末尾使用，也能在任何仓库里零配置直接导读**陌生文件、历史 Commit 或 PR Diff**。

### 4. `cw-learn` — 让工作流越用越懂你
把你的个人工程审美和审查标准沉淀下来，跨项目复用。
- **纯 Markdown，完全归你所有**：按阶段保存在 `~/.config/cw/learnings/{design,build,walkthrough}.md`（例如“写代码时可读性高于社区惯用简写”、“设计阶段把安全相关约束放到可见正文”）。
- **越用越精简，绝不偷偷修改**：不会把某个项目的临时需求混进你的个人习惯里，并会自动合并重复条目、清理过时规则；每次更新前都会先给你看改动对比，你明确同意后才保存。

---

## 端到端完整示例

查看一个零依赖 Ruby CLI（[`early-cancellation-refund-proration-cli`](https://github.com/benjis/CW-Demos/tree/main/early-cancellation-refund-proration-cli)）从 **设计 → 实现 → 导读** 的真实全流程产物：

| 阶段 | 产物链接 | 重点看什么 |
| --- | --- | --- |
| **1. 设计（Design）** | [`design.zh-CN.md`](https://github.com/benjis/CW-Demos/blob/main/early-cancellation-refund-proration-cli/.cw/slices/refund-proration-cli/design.zh-CN.md) | 白板口吻大白话、核心协作骨架，以及自动折叠的 `Agent Guardrails`。 |
| **2. 实现（Build）** | [`build-design.zh-CN.md`](https://github.com/benjis/CW-Demos/blob/main/early-cancellation-refund-proration-cli/.cw/slices/refund-proration-cli/build-design.zh-CN.md) | `Structural Delta` 自主微决策、8/8 需求验证表，以及折叠的机器测试证据。 |
| **3. 导读（Walkthrough）** | [`walkthrough.zh-CN.md`](https://github.com/benjis/CW-Demos/blob/main/early-cancellation-refund-proration-cli/.cw/slices/refund-proration-cli/walkthrough.zh-CN.md) | L1 跨文件执行主干树 + L2 行内 `# ↳` 真实数据变形与反事实检查。 |
| **4. 偏好学习（Learn，可选）** | [`learnings/build.md`](https://github.com/benjis/CW-Demos/blob/main/learnings/build.md)（[理念说明](https://github.com/benjis/CW-Demos/blob/main/learnings/README.md)） | 可选的个人代码可读性偏好——解释了为什么生成的 Ruby 代码刻意使用显式 `if/else` 和 `return`，而非“聪明”的惯用简写。 |

---

## 安装方式

### 方式一：DeepSeek Harness (DSH) 插件
自动安装并挂载全部 4 个独立 Skill：
- **CLI：** `dsh plugin add dsh-comprehension-workflow`
- **桌面端：** **Settings → Plugins → Add plugin** → `dsh-comprehension-workflow`

### 方式二：Skills CLI (`npx skills add`)
适用于 Claude Code、Antigravity、Codex、OpenCode 等支持 Agent Skills 的宿主：

```bash
npx skills add benjis/Comprehension-Workflow --skill cw-design cw-build cw-walkthrough cw-learn
```

### 方式三：直接复制（任意 Agent Harness）
克隆本仓库后，将 `skills/cw-{design,build,walkthrough,learn}` 复制到对应宿主的 Skills 目录（如 `.agents/skills/`、`.claude/skills/` 或 `~/.agents/skills/`）。每个 Skill 均为自包含目录，目标项目无需执行 `npm install`。

---

## 适用场景

CW 专注把**范围清晰的功能切片**转化为**经过独立验证、易于人类理解的工程实现**。

- **最适合**：可以在一次评审内对齐、交付并完全理解的独立功能切片。
- **不必走全流程**：1–2 行小改动直接改即可；超大跨模块需求建议先拆成独立切片。
- **随时独立使用 `cw-walkthrough`**：零配置快速读懂陌生模块、PR Diff 或历史 Commit。

---

## 配置与本地目录

| 路径 / 环境变量 | 用途 |
| --- | --- |
| `.cw/` | 当前仓库的工作区状态目录，存放 `design.md` 与 `build-design.md`（建议将 `/.cw/` 加入 `.gitignore`）。 |
| `~/.config/cw/learnings/` | 个人偏好目录，存放 `design.md`、`build.md`、`walkthrough.md`（可通过 `CW_LEARNINGS_DIR` 覆盖）。 |
| `CW_VERIFIER_CMD` | 可选外部无头 CLI 命令，用于在 `cw-build` 中启用跨模型只读对抗审查。 |

---

## 开发与验证

4 个 Skill 全部使用 TypeScript（`src/cw-*/*.mts`）编写，编译为零运行时依赖的 ESM（`skills/cw-*/scripts/*.mjs`），配合 Biome 与 Vitest 保障质量：

```bash
npm ci
npm run check   # build -> typecheck -> biome lint -> vitest
```

---

## 相关研究

CW 源自日常工程实践，其核心思路与 2026 年多项 AI 辅助软件工程研究不谋而合：

| CW 实践 | 相关研究（2026） | 关联点 |
| --- | --- | --- |
| **1.5 屏设计稿与 `build-design.md`** | • Tavantzis 等，[*Cognitive Debt in the GenAI Era*](https://arxiv.org/abs/2610.37888)<br>• Mitchell 等，[*AI Agents Push Humans Out of the Loop*](https://arxiv.org/abs/2608.23642) | 用可控切片与渐进披露对抗“认知债”与走过场式评审。 |
| **Diff-First 独立验证** | • Cannavale 等，[*Specification-Driven Governance for Fairness-by-Design in Agentic Software Engineering*](https://arxiv.org/abs/2611.03231) | 保障规范可追溯性，在签收前拦截测试作弊与范围蔓延。 |
| **纯只读分层导读** | • Vineis 等，[*Explaining AI Agents Through Execution Traces*](https://arxiv.org/abs/2609.06063) | 立足真实源码与真实测试数据变形，同时保持工作区零污染。 |
| **人工授权的 `cw-learn`** | • Yan 等，[*From Watching to Steering (VibeTrace)*](https://arxiv.org/abs/2611.04466) | 形成观察 → 纠偏 → 沉淀闭环，同时保证每次写入均经人类明确确认。 |

## 反馈与开源协议

欢迎通过 [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues) 提交问题与建议。  
基于 [MIT License](LICENSE.md) 开源。
