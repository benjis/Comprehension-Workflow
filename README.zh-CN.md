# Comprehension Workflow (CW)

[English](README.md) · **简体中文**

**一套为工程师打造的、以“人类可理解性（Comprehension）”为第一原则的 AI 编码工作流。**

AI 编码代理可以在几分钟内生成上千行代码，却可能让你花几小时去弄清它到底改了什么、为什么这么改、它偷偷做了哪些假设、以及生成的测试到底有没有测到点子上、生成的代码是如何工作的。**人类理解力的扩展速度，跟不上 AI 生成代码的速度。**

可理解性应该贯穿整个开发生命周期，而不是代码写完后的事后补救。**Comprehension Workflow (CW)** 用 **4 个独立、零运行时依赖的 Skill**（`cw-design`、`cw-build`、`cw-walkthrough`、`cw-prefs`）解决这个痛点。它只专注打通**设计 → 实现 → 导读**的小闭环，外加**个人偏好（Prefs）**，不强行捆绑项目管理或重型规划框架，可以和你现有的需求与规划流程无缝配合。

> *这份 README 本身就践行 CW 的渐进式披露原则：默认只展开人类真正关心的高信噪比信息，其余细节按需折叠。*

**前置条件：** Git 与 **Node.js 18+**（零运行时第三方依赖）。

---

## 工作流闭环

```mermaid
flowchart LR
    design["cw-design<br/>对齐清晰设计与<br/>关键取舍"] --> build["cw-build<br/>自治 TDD 与<br/>独立对抗审查"]
    build --> walkthrough["cw-walkthrough<br/>代码优先原地折叠<br/>代码导读"]
    design -.-> prefs["cw-prefs<br/>沉淀个人工程<br/>审美与偏好"]
    build -.-> prefs
    walkthrough -.-> prefs
```

| Skill | 核心定位 | 如何运作 |
| --- | --- | --- |
| **`cw-design`** | **把给人看和给机器看的信息彻底分开** | *开发者必须理解自己所负责代码背后的设计决策与取舍。*<br>• 传统 AI 设计稿把人读的业务取舍和 AI 读的施工指令混成一团，造成极大阅读负担；`cw-design` 将两者彻底分离。<br>• 先拦截过大切片，按因果顺序摊开核心决策（`目标与范围` → `用法` → `核心业务逻辑` → `前提与关键取舍` → `架构与数据`，含显式 `影响范围` 与清理清单），把施工期机械约束自动折叠。<br>• 批准前可随时直接在编辑器里修改。 |
| **`cw-build`** | **放手跑 TDD、越界门禁与独立对抗审查** | *AI 生成的代码应该在设计上就易于理解，而不是靠事后解释去掩盖复杂度。*<br>• 执行双层 TDD，遇业务盲区立即停手不瞎猜，提交后运行确定性越界门禁（Blast Radius Gate）。<br>• 由全新空白上下文的只读子 Agent——或接入另一个模型做**跨模型对抗性审查**——专门审计 `git diff` 中的契约违背、测试作弊与范围蔓延（让同一个 Agent 自查只会替自己的捷径找借口）。<br>• 最终产出强调**完备性（Completeness）**的竣工图纸（`build-design.md`），让你一眼核对已批准的设计要求是否全部被测试覆盖。 |
| **`cw-walkthrough`** | **代码优先、原地折叠、零跳跃导读（Inline Peek）** | *代码导读不应只是把代码换句话复述一遍，而应帮你建立它真实运行时的心智模型。*<br>• 直接展示入口真实源码，在调用处原地折叠关键子方法，消除跨文件跳跃疲劳。<br>• 只标注真实测试数据变形、隐性逻辑与反事实检验，以及可选的跨语言语法桥接。<br>• 全程绝对只读，不改动工作区一行代码。 |
| **`cw-prefs`** | **按阶段隔离的个人偏好** | *每个人理解代码的方式各不相同。AI 辅助开发应该适应开发者，而不是反过来。*<br>• 按阶段（`design`、`build`、`walkthrough`）沉淀你的工程审美与阅读习惯。<br>• 不同于越堆越长的静态全局规则文件，它按阶段隔离、自动去重瘦身，且每次修改前都会展示 Diff 等待你明确确认。 |

---

## 为小切片而生（而非长程自治运行）

长程自治 Agent 在开放式探索或一次性原型里或许有用武之地，但在企业级业务逻辑开发中，它只会不断累积静默漂移（Silent Drift），最终让代码审查与审计彻底失控。即便是兜售长程自治 Agent 的 AI 公司，内部工程师也不靠这种方式交付大 PR，而是每天合并大量小而可审的 PR。

- **最适合**：能在一次评审内对齐、交付并完全理解的独立功能切片。
- **不必走全流程**：1–2 行小修直接手改；超大跨模块需求先拆成小切片。
- **随时独立使用 `cw-walkthrough`**：零配置快速读懂任何陌生文件、历史 Commit 或 PR Diff。

---

## 工作区产物与配置

CW 的所有产物和配置都透明可控：

| 路径 / 环境变量 | 用途 |
| --- | --- |
| `.cw/` | 当前仓库的工作区目录，存放所有生成的产物（`design.md`、`build-design.md` 等）。建议加入 `.gitignore`，也可以随时把竣工稿或保存下来的导读移出并归档到项目的 `docs/` 目录中。 |
| `~/.config/cw/prefs/` | 个人偏好目录，分阶段存放 `design.md`、`build.md`、`walkthrough.md`，可随时直接编辑（可通过 `CW_PREFS_DIR` 覆盖路径）。 |
| `CW_VERIFIER_CMD` | 可选外部无头 CLI 命令，用于在 `cw-build` 中接入其他模型执行**跨模型只读对抗审查**。 |

---

## 端到端实例

查看一个零依赖 TypeScript 库模块（[`proration-refund`](https://github.com/benjis/CW-Demos/tree/main/proration-refund)）从 **需求 → 设计 → 实现 → 导读** 的真实全流程产物：

| 阶段 | 产物链接 | 重点看什么 |
| --- | --- | --- |
| **0. 原始需求（Task）** | [`task.zh-CN.md`](https://github.com/benjis/CW-Demos/blob/main/proration-refund/task.zh-CN.md)（[English](https://github.com/benjis/CW-Demos/blob/main/proration-refund/task.md)） | 极简纯业务需求——不剧透实现细节，看 `cw-design` 如何自主推演边界与精度策略。 |
| **1. 设计（Design）** | [`design.zh-CN.md`](https://github.com/benjis/CW-Demos/blob/main/proration-refund/.cw/slices/proration-refund/design.zh-CN.md) | 人类可读的业务取舍、整数分与无时区 API 契约，以及自动折叠的 `Agent Guardrails`。 |
| **2. 实现（Build）** | [`build-design.zh-CN.md`](https://github.com/benjis/CW-Demos/blob/main/proration-refund/.cw/slices/proration-refund/build-design.zh-CN.md) · [`proration-refund.ts`](https://github.com/benjis/CW-Demos/blob/main/proration-refund/src/proration-refund.ts) | `Structural Delta`、1-to-1 分组验证清单（含全年 PBT 性质测试）、折叠机器证据，以及最终生成的零依赖源码。 |
| **3. 导读（Walkthrough）** | [`walkthrough.zh-CN.md`](https://github.com/benjis/CW-Demos/blob/main/proration-refund/.cw/slices/proration-refund/walkthrough.zh-CN.md) | 代码优先 + 原地折叠（Inline Peek）、真实数据变形（`// ↳`）、反事实检验（`// !`），以及面向 Ruby 开发者的 `[TypeScript→Ruby]` 语法桥接。 |
| **4. 个人偏好（Prefs，可选）** | [`cw-prefs/build.md`](https://github.com/benjis/CW-Demos/blob/main/cw-prefs/build.md) · [`cw-prefs/walkthrough.md`](https://github.com/benjis/CW-Demos/blob/main/cw-prefs/walkthrough.md)（[说明](https://github.com/benjis/CW-Demos/blob/main/cw-prefs/README.md)） | 个人偏好配置——对照看出为什么生成的 TS 代码刻意采用显式控制流，以及导读为何自动用 Ruby 类比讲解语法。 |

---

## 安装方式

按你使用的 Agent 宿主展开对应步骤：

<details>
<summary><strong>Claude Code（原生插件）</strong></summary>

```bash
claude plugin marketplace add benjis/Comprehension-Workflow
claude plugin install cw@comprehension-workflow
```

安装后可直接通过 `/cw:cw-design`、`/cw:cw-build`、`/cw:cw-walkthrough`、`/cw:cw-prefs` 调用。

</details>

<details>
<summary><strong>OpenAI Codex CLI（原生插件）</strong></summary>

```bash
codex plugin marketplace add benjis/Comprehension-Workflow
codex plugin add cw@comprehension-workflow
```

</details>

<details>
<summary><strong>OpenCode / Antigravity / 任意 Agent Skills 宿主（<code>npx skills add</code>）</strong></summary>

OpenCode 原生零配置扫描 `.opencode/skills/`、`~/.config/opencode/skills/`、`.agents/skills/` 与 `.claude/skills/`：

```bash
npx skills add benjis/Comprehension-Workflow --skill cw-design cw-build cw-walkthrough cw-prefs
```

</details>

<details>
<summary><strong>DeepSeek Harness (DSH) 插件</strong></summary>

自动安装并挂载全部 4 个独立 Skill：
- **CLI：** `dsh plugin add dsh-comprehension-workflow`
- **桌面端：** **Settings → Plugins → Add plugin** → `dsh-comprehension-workflow`

</details>

<details>
<summary><strong>直接复制（离线 / 自定义宿主）</strong></summary>

克隆本仓库后，将 `skills/cw-{design,build,walkthrough,prefs}` 复制到对应宿主的 Skills 目录（如 `.agents/skills/`、`.opencode/skills/`、`.claude/skills/` 或 `~/.agents/skills/`）。每个 Skill 均为自包含目录，目标项目无需执行 `npm install`。

</details>

---

## 参考信息

<details>
<summary><strong>开发与本地验证</strong></summary>

4 个 Skill 全部使用 TypeScript（`src/cw-*/*.mts`）编写，编译为零运行时依赖的 ESM（`skills/cw-*/scripts/*.mjs`），配合 Biome 与 Vitest 保障质量：

```bash
npm ci
npm run check   # build -> typecheck -> check:manifests -> biome lint -> vitest
```

</details>

<details>
<summary><strong>相关研究（2026）</strong></summary>

CW 源自日常工程实践，其核心思路与 2026 年多项 AI 辅助软件工程研究不谋而合：

| CW 实践 | 相关研究（2026） | 关联点 |
| --- | --- | --- |
| **聚焦设计稿与 `build-design.md`** | • Tavantzis 等，[*Cognitive Debt in the GenAI Era*](https://arxiv.org/abs/2610.37888)<br>• Mitchell 等，[*AI Agents Push Humans Out of the Loop*](https://arxiv.org/abs/2608.23642) | 用可控切片与渐进披露对抗“认知债”与走过场式评审。 |
| **Diff-First 独立验证** | • Cannavale 等，[*Specification-Driven Governance for Fairness-by-Design in Agentic Software Engineering*](https://arxiv.org/abs/2611.03231) | 保障规范可追溯性，在签收前拦截测试作弊与范围蔓延。 |
| **纯只读代码导读** | • Vineis 等，[*Explaining AI Agents Through Execution Traces*](https://arxiv.org/abs/2609.06063) | 立足真实源码与真实测试数据变形，同时保持工作区零污染。 |
| **人工授权的 `cw-prefs`** | • Yan 等，[*From Watching to Steering (VibeTrace)*](https://arxiv.org/abs/2611.04466) | 形成观察 → 纠偏 → 沉淀闭环，同时保证每次写入均经人类明确确认。 |

</details>

---

欢迎通过 [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues) 提交问题与建议 · 基于 [MIT License](LICENSE.md) 开源。
