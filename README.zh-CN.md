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
告别走过场式的冗长的设计审查流程。生成一份给人和AI都可用的设计稿。
- **默认 1.5 屏可读**：聚焦在真正对人类有意义的必读的核心决策（`目标与范围`、`用法`、`架构与数据` 含明确 `影响范围`、`规则与边界情况`、`假设与权衡`）。
- **交给AI的信息自动折叠**：并非一切设计细节都需要给人类来审核，例如：非目标、防御性测试清单、可逆局部实现等，AI做的更好的细节可折叠进 `<details>Agent Guardrails</details>`。 这样评审时不占用人类阅读空间，实现时AI依然严格执行约束。
- **随时修改设计稿或提供设计反馈**：批准前你可以随时在编辑器里直接修改AI生成的设计稿，也可给出修改建议（Feedback），让它自行修改。

### 2. `cw-build` — 放手跑 TDD + 可选跨模型对抗式审查
设计一旦对齐，剩下的脏活累活交给AI代理自动推进完成。
- **契约驱动的双层 TDD**：自动编写端到端 Acceptance Tests 与公共接口 Unit Tests，遇到微小实现细节自主合理拍板并留痕，不频繁打断你。
- **独立 Diff-First 验证（支持跨模型对抗审查）**：测试全绿后，由一个全新的只读验证器逐行审查 `git diff`，专抓**测试作弊**、**范围蔓延**和**静默退化**。默认调用宿主全新只读 sub-agent，你也可以通过环境变量 `CW_VERIFIER_CMD` 接入**外部无头 CLI（如另一个不同的模型）**，实现真正的跨模型交叉审查。
- **清晰的 `build-design.md`**：实现阶段最终交付一份如实反映最终编码实现的设计文档。一眼看清与原批准设计稿的偏差和需求覆盖表，以及审查细节。

### 3. `cw-walkthrough` — 补齐缺失的实现阶段细节
既然实现阶段是黑盒，我们需要在它结束后快速补齐缺失的心智模型，让你有底气开 PR，而不是盲目盖章。
- **先看全局脉络**：默认用 1–1.5 屏的调用关系图，把业务需求、跨文件/跨类的协作流程，以及构建过程中的意外改动穿成一条线。
- **再按需看核心代码**：对拿不准的函数随时展开，直接看真实源码——行内会用 `// ↳` 注释代入真实测试数据，一步步标出数据怎么变化，并顺手点出关键防御代码“删掉会出什么问题”。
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
| **4. 偏好学习（Learn，可选）** | [`learnings/build.md`](https://github.com/benjis/CW-Demos/blob/main/early-cancellation-refund-proration-cli/learnings/build.md)（[理念说明](https://github.com/benjis/CW-Demos/blob/main/early-cancellation-refund-proration-cli/learnings/README.md)） | 可选的个人代码可读性偏好——解释了为什么生成的 Ruby 代码刻意使用显式 `if/else` 和 `return`，而非“聪明”的惯用简写。 |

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
