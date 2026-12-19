# Comprehension Workflow

[English](README.md) · **简体中文**

**跟上 AI 的开发速度，同时牢牢掌控每一行代码。**

AI Agent 五分钟就能写出上千行代码——但你可能要花两个小时去弄清楚：它到底改了什么、偷偷做了哪些假设、这些测试到底有没有验证核心逻辑。

**Comprehension Workflow（CW）** 用一套轻量的工程闭环解决这个问题：写代码前先对齐一份高信噪比的设计稿，批准后由 Agent 在独立分支上全自动完成 TDD 实现与独立验证，最后用调试器视角的 Walkthrough 快速审阅交付。**全程你只需在两个节点介入：写代码前批设计，验证通过后审结果。**

---

## 30 秒上手

**环境要求：** Git 与 Ruby 3.3+（仅使用标准库，**零外部 Gem 依赖**）；如通过 `npx skills add` 安装则需 Node.js 22.20+，搭配任意支持 Skill/插件的 Coding Agent（Codex、Claude Code、OpenCode 或 DeepSeek Harness）。

<details>
<summary>缺少 Ruby 3.3+？（1 分钟快速配置）</summary>

- **macOS（Homebrew）**：`brew install ruby`（安装后确保 Homebrew 的 Ruby 在 `PATH` 前列）
- **macOS / Linux / WSL（[mise](https://mise.jdx.dev/)）**：`mise use -g ruby@3.3`
- **验证**：运行 `ruby -v`，确认输出 `ruby 3.3.x` 或更高版本

</details>

### 安装
```bash
npx skills add benjis/Comprehension-Workflow --skill cw
```

<details>
<summary>更多安装方式（全局安装、指定 Agent、锁定版本、DeepSeek Harness）</summary>

- **全局安装**（所有项目通用）：`npx skills add benjis/Comprehension-Workflow --skill cw --global`
- **指定 Agent**（如 `codex`、`claude-code`、`opencode`）：`npx skills add benjis/Comprehension-Workflow --skill cw --agent codex`
- **锁定发布版本**：`npx skills add benjis/Comprehension-Workflow@v0.6.3 --skill cw`
- **本地仓库安装**：`npx skills add /path/to/Comprehension-Workflow --skill cw`
- **DeepSeek Harness（DSH）**：
  - CLI：`dsh plugin add dsh-comprehension-workflow`
  - 桌面端：**Settings → Plugins → Add plugin** → 输入 `dsh-comprehension-workflow`

</details>

### 零门槛首次体验
开启新的 Agent 会话，选一个入口直接试试：

```text
# 零准备成本——在任意现有仓库直接只读导读代码
$cw walkthrough PaymentProcessor#process
$cw walkthrough staged diff

# 或完整交付一个小功能切片
$cw design 实现幂等退款
```

*（Codex 用 `$cw`，Claude Code 用 `/cw`，OpenCode 用 `@cw`，DSH 或其他 Agent 直接说 `cw ...` 即可。可运行 `cw version` 确认当前版本。）*

---

## 工作流程一览

```mermaid
flowchart TD
    design["设计"] --> design_review{"1. 人工设计审核"}
    design_review -->|反馈| design
    design_review -->|批准| requirement_extraction

    subgraph autonomous["设计获批后全自动执行"]
        requirement_extraction["提取行为需求"] --> test_preparation["准备验收测试"]
        test_preparation --> implementation["TDD 实现"]
        implementation --> verification["独立验证"]
    end

    verification -->|修复| implementation
    verification -->|设计缺陷| design
    verification -->|验证通过| verified_review{"2. 已验证审阅"}
    verified_review -.-> walkthrough["调试器导读（可选）"]
    walkthrough -.->|返回| verified_review
    verified_review -->|打磨改进| implementation
    verified_review -->|完成| complete(["已完成"])

    design_review -.-> learning["cw learn（可选）"]
    verified_review -.-> learning
    walkthrough -.-> learning
```

1. **对齐设计稿。** Agent 起草一份精简的 Markdown 设计稿（`v1.md`）——你可以直接在磁盘上微调，回复 **Feedback**（多轮修订自动给出精确 `diff`），或回复 **Approve** 锁定行为契约。
2. **全自动实现与验证。** 批准后无需插手：Agent 自动提取行为需求、先写验收测试、在独立分支上按 TDD 实现（为新拆分的带行为类补齐公开接口单元测试），并把确切的 Git Commit 交给独立验证器核查。
3. **带完整证据审阅。** 验证通过后，CW 会自动生成独立的 `build-design.md`（包含 `Source Commit`、结构增量及 1:1 测试覆盖矩阵），并暂停在**已验证审阅**阶段。
4. **导读、打磨、沉淀或完成。** 随时用 `cw walkthrough` 追踪代码、用 `cw implement` 细节打磨（改完自动重跑独立验证）、用 `cw learn` 沉淀个人偏好，满意后回复 `Finish` 归档（可选择将最终 `build-design.md` 导出至 `docs/designs/<slice-id>.md` 随 PR 提交）。

---

## 为什么工程师喜欢 CW

### 1. 为人扫读而写的设计稿 + 永不过期的 `build-design.md`
- **拒绝大段废话**：设计稿正面只保留人类拍板所需的高信噪比内容（约 1.5 屏）——目标与用法、带具体示例值的分行 `Input:` / `Output:` 接口骨架（优先于按需生成的 Mermaid 图）、3–5 条核心不变量（`Core Invariants`）、真正存在决策分歧的边界条件，以及**假设在前、单向门权衡在后**的 `Assumptions & Trade-offs`。
- **就地折叠 `Agent Guardrails`**：非目标边界（Out of Scope）、防御性测试清单、可逆局部实现选择和冗长 Schema 全部折叠在各章节内的 `<details>` 块里——对 Agent 强制生效，但不占用你的审阅精力。
- **竣工设计稿强制同步与按需入库**：每次独立验证 `conformant` 后，CW 都会重读真实 Commit 自动生成完整独立的 `build-design.md`，内含 `Source Commit`、带状态徽章的 `Structural Delta`（`🟢 As Designed`、`🔵 Added`、`🟡 Modified`、`🔴 Removed`，或明确声明零结构偏差）、骨架 `diff`、折叠的未变更章节，以及 1:1 的 **`Verification & Coverage` 覆盖矩阵（`✅ Tested` / `⚠️ Not Tested`）**。`Finish` 时可将它导出到 `docs/designs/<slice-id>.md` 作为永久架构文档入库，同时继续保持 `.comprehension-workflow/` 过程产物被 Git 忽略。

### 2. 分层 TDD 与独立验证
- **验收测试 + 公开接口单元测试**：端到端验收测试守住已批准契约；隔离的单元测试覆盖每个新拆分的带行为类，且**只测公开接口**（不耦合 `private` 方法），方便你后续安全重构。
- **打破“自己写、自己测、自己宣布通过”**：独立验证器直接对照锁定的 `Approved Design`、真实 Git Commit 与命令运行日志逐项核查，只有 `conformant` 才会交回给你审阅。

### 3. 调试器视角的源码导读（`cw walkthrough`）
- **对话直出、1 屏看懂**：不再逐行翻译代码，也不会默认往仓库里堆过时的文档。`cw walkthrough <目标>` 像资深工程师带你打断点调试一样——只抓 3–5 个关键断点，用 **State-Delta 表格**追踪真实数据变化，给出 15–30 行紧贴代码行上方的内联注释片段、可折叠的边缘路径，以及 2–3 个交互式 **Step Into** 钻取入口。
- **独立可用、默认只读**：脱离工作流也能在任意项目里分析类、方法、Commit 或暂存区 Diff，仅在你明确要求导出时才写入 Markdown 文件。详见[源码导读指南](skills/cw/references/walkthrough/walkthrough.md)。

### 4. 越用越顺手的个人偏好（`cw learn`）
- **贴合你的阅读与编码习惯**：个人偏好以纯 Markdown 存放在 `~/.config/comprehension-workflow/`（可通过 `CW_PERSONAL_POLICY_DIR` 自定义）。CW 会自动分层发现 `policies/design*.md`、`policies/implementation*.md`、各语言策略（如 `policies/ruby.md`、`policies/ruby_*.md`、`policies/implementation/ruby/*.md`）及 `policies/walkthrough*.md`，并在进入阶段时显式报告 `loaded_policies`。
- **一步沉淀（`cw learn`）**：审查或导读中发现任何可复用经验，一句 `cw learn` 即可生成带精确 `diff -u` 的规则追加或修改提案；只有你明确确认后才会写入，从下一个切片起自动生效。详见[策略指南](skills/cw/references/personal-comprehension-policy.md)。

---

## 实战案例

以下是使用 CW 在 [Comprehension-Code](https://github.com/benjis/Comprehension-Code) 中完成 **Ticket 06（双语 Onboarding）** 的真实过程：

1. **设计对齐 *（人工介入）*：**
   > **你：** `$cw design Add bilingual (en/zh) onboarding support and fix multi-line code indentation`  
   > **CW：** 生成 `versions/v1/v1.md` 并暂停等待**人工设计审核**。  
   > **你：** `Feedback: 在 Usage 里补一个终端实际渲染示例，另外把 OnboardCommand#initialize 的参数控制在 5 个以内。`  
   > **CW：** 修订为 `v2.md` 并展示精确 diff。  
   > **你 *（可选）*：** `$cw learn CLI 切片的设计稿必须在 Usage 中给出具体的终端渲染示例。`  
   > **你：** `Approve`

2. **实现与独立验证 *（全自动执行）*：**
   CW 提取行为需求（`BR-001`–`BR-010`）、先写验收测试与单元测试、在独立分支上按 TDD 完成实现并提交，最后交由独立验证器核查。确认 `conformant` 后，CW 自动同步 `build-design.md`（若存在结构增量）并暂停等待审阅。

3. **审阅、打磨、学习或完成 *（人工介入）*：**
   - **源码导读：** 运行 `$cw walkthrough OnboardCommand#call`，用调试器视角快速看懂核心逻辑。
   - **细节打磨：** 运行 `$cw implement 将语言文件重命名为 ruby_v1_zh.yml`——修改后自动重跑独立验证。
   - **沉淀偏好：** 用 `$cw learn` 永久记住你的阅读习惯（下图是早期 `v0.6.1` 版本用 `cw learn` 定制行内注释的真实效果，该风格现已直接成为 `v0.6.3` 的内置默认）：

   ![cw learn 学习前后的源码导读对比](images/walkthrough-before-after.png)

   - **完成归档：** 确认满意后回复 `Finish` 封存切片。

---

## 适用场景与切片粒度

CW 专注把**范围清晰的小切片**交付为**可理解、已验证的代码**，不替代你常用的上游需求探索、写 Spec 或拆票工具。

- **最适合**：边界清楚、单次能完整理解并把关的功能单元。
- **没必要走全流程**：改一两行的小改动直接改就行；跨多个模块的大需求建议先拆成几个小切片。

---

## 命令速查

| 命令 | 用途 |
| --- | --- |
| `cw` / `cw status` | 查看工作流进度、当前阶段、可用操作、证据及 `build_design` 实时状态。 |
| `cw design [目标]` | 开启新切片，或起草、修订、继续待处理的设计审核。 |
| `cw implement [改进内容]` | 继续全自动实现/验证，或打磨已验证的实现并自动重跑独立验证。 |
| `cw walkthrough [目标]` | 基于真实运行态采集的调试器源码导读（支持当前切片、文件、方法、Commit 或 Diff；不可采集时显式静态降级）。 |
| `cw learn <反馈>` | 将可复用反馈提炼为带精确 diff 的个人策略更新提案。 |
| `cw policy [阶段\|init]` | 查看生效的策略文件、规则内容及 `ignored_files`，或运行 `cw policy init` 初始化默认策略文件。 |
| `cw version` | 查看已安装的 CW 版本号。 |

底层 Ruby CLI 用法参见[交互指南](skills/cw/references/interaction.md)。

---

## 配套项目：Comprehension-Code

希望 AI 从第一行代码就按你最顺眼的 Ruby 风格书写？可以搭配 **[Comprehension-Code](https://github.com/benjis/Comprehension-Code)**——通过一组简短的风格二选题，自动导出可读性策略与 Linter 配置，直接接入 CW 的策略目录。

---

## 开发与打包

将本地改动（含未提交变更）安装到独立测试项目中验证：

```bash
bin/dev-install ~/Sources/example-project
cat ~/Sources/example-project/.agents/skills/cw-dev/DEV-BUILD
bin/dev-uninstall ~/Sources/example-project
```

同步 `VERSION`/`CHANGELOG.md` 元数据、刷新 `SHA256SUMS` 并校验单源 `skills/cw/` 发布包：

```bash
ruby bin/release --build
ruby bin/release --check
```

工作流产物保存在目标项目的 `.comprehension-workflow/` 下（默认 Git 忽略）。

## 相关研究与工程脉络

Comprehension Workflow 源于一线工程实践而非纯学术复现，但它的核心设计与近年软件工程及人机协同领域的多篇 2026 年前沿研究高度呼应，也在关键落地环节做出了刻意的工程取舍：

| CW 核心机制 | 相关研究（2026） | 共识与工程取舍 |
| --- | --- | --- |
| **约 1.5 屏可扫读设计稿、折叠 `Agent Guardrails` 与强制 `build-design.md`** | • Tavantzis 等，[*Cognitive Debt in the GenAI Era - Listening to Practitioners' Voices on the Loss of Understanding*](https://arxiv.org/abs/2610.37888)（`arXiv:2610.37888`）<br>• Mitchell, Ghosh, & Passi，[*AI Agents Push Humans Out of the Loop*](https://arxiv.org/abs/2608.23642)（`arXiv:2608.23642`） | 通过小粒度切片、理解门禁与人机关注点分层披露，正面应对 AI 时代的“认知负债（Cognitive Debt）”与人工审核橡皮图章化。 |
| **SHA-256 设计锁、原子 `commit-source` 与独立验证器** | • Cannavale 等，[*Specification-Driven Governance for Fairness-by-Design in Agentic Software Engineering: How Far Can We Go?*](https://arxiv.org/abs/2611.03231)（`arXiv:2611.03231`） | 呼应论文的核心发现——“规约让意图可追踪，但不会自动强制执行”；CW 将 `completion.json` 强绑定于独立验证器的 `conformant` 结论与最新的 `build-design.md`。 |
| **运行态取证导读（Two-Phase Capture + 确定性回滚）** | • Vineis 等，[*Explaining AI Agents Through Execution Traces*](https://arxiv.org/abs/2609.06063)（`arXiv:2609.06063`） | 基于真实执行轨迹消除解释幻觉；CW 进一步将轨迹取证延伸到*目标业务程序本身*，以语言无关的 JSONL 插桩与 `ensure` 块 `git reset --hard` 保证零污染。 |
| **人工显式审批的 `cw learn` 个人策略闭环** | • Yan 等，[*From Watching to Steering: Enabling Human-Coding Agent Collaboration through Execution Traces* (VibeTrace)](https://arxiv.org/abs/2611.04466)（`arXiv:2611.04466`） | 共享“观察 → 干预 → 演化”的闭环理念，但刻意放弃黑盒自动改写技能，要求所有偏好沉淀都经过精确 `diff -u` 审阅与显式批准。 |

## 反馈与开源协议

欢迎在 [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues) 提交建议与问题。  
本项目基于 [MIT License](LICENSE.md) 开源。
