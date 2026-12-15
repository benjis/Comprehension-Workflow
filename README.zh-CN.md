# Comprehension Workflow

[English](README.md) · **简体中文**

> **一套为“理解”而设计的工作流——来自工程师，服务于工程师。**
>
> 一套面向严肃软件工程的结构化 AI 协作工作流，让 AI 生成的代码更容易被理解、审查、修改，并便于长期维护。

## 我们的信念（What We Believe）

**对业务软件开发而言，模型智能早已饱和。真正的瓶颈已经转移——不再是代码生成速度，而是人类的理解带宽远远跟不上代码生成的速度。**

AI Coding Agent 连续运行一小时生成的代码，人类工程师可能需要花一周才能通读和消化。随着生成越来越快、任务越跑越长，**心智模型漂移（Mental Model Drift）**会迅速累积——AI 能产出的代码，与开发者真正能够理解、审查、维护并为之负责的代码之间，正在形成越来越大的鸿沟。

我们相信：

- **人类的理解能力，无法随着 AI 的代码生成速度同步增长。**
- **理解应该贯穿整个软件开发过程，而不是等代码写完后再补解释。**
- **AI 生成的代码应该在设计上就容易理解，而不是依赖事后解释来弥补复杂性。**
- **源码讲解不应该只是复述代码做了什么，更应该帮助开发者建立心智模型、看清代码如何运行。**
- **开发者应该理解自己负责的代码背后的设计决策与取舍。**
- **每个人的理解方式都不同。AI 辅助开发应该适应开发者，而不是要求开发者适应 AI。**

Comprehension Workflow 将这些理念落实到实际开发流程中：把复杂需求拆成人类能够消化的小切片，让设计、实现、验证和导读的每一步都清晰可见，从而让开发者始终掌控架构与代码。

**AI 负责生成代码，但人类仍然需要理解这些代码。**

## 前置假设与适用边界（Before You Start）

Comprehension Workflow 专注于**从“清晰的小切片”到“已验证、可理解的生产代码”**这一段核心交付闭环。

- **不替代上游需求工具**：CW **不提供**需求探索（Requirement Discovery）、规约生成（Spec Generation）或自动拆票（Ticket Sizing）。你可以自由使用任何顺手的现有工作流或 Skill，完成上游的需求澄清与拆解。
- **什么是合适的实现切片（Implementation Slice）**：当你准备好一个**大小适合你理解的功能切片**时，就可以交给 CW 来实现。
  - **不要太大**：过大的任务虽然 CW 也能执行，但会迅速超出人类的单次审查带宽，失去“可理解”的意义。
  - **不要太小**：琐碎的一两行重构没必要走完整工作流。
  - **理想粒度**：一个边界清晰、对你来说没有理解负担的小功能单元。

## 核心机制（Core Mechanisms）

### 1. 先对齐设计，验证后自动合成竣工稿（Design & Standalone As-Built Design）

写代码前，Agent 会先起草一份直白易读的 Markdown 设计稿，明确目标边界、用法示例、外部输入示例 Schema（如 YAML/JSON/API）、带单行职责注释的核心接口骨架、边界规则与权衡取舍。只有经过你批准后，才进入实现阶段。

传统设计文档往往写完就开始腐烂。在 CW 中，当独立验证通过后，若实现阶段为了保持代码整洁而拆分出了新的内部类或模块，CW 会重新阅读最终已验证 Commit 的真实源码，以 `Approved Design` 为基础，自动合成一份**完整独立的竣工设计稿（`build-design.md`）**——包含 `Structural Delta` 变更表、更新后的协作图、带职责注释的公开/核心接口骨架以及真实文件布局，可直接作为 PR / Code Review 的导读材料。

### 2. 分层测试与独立验证（Layered Testing & Independent Verification）

为了打破单 Agent“自己写代码、自己写测试、自己宣布通过”的自说自话循环，CW 在实现与验证阶段引入了两道防线：

- **清晰的测试分层**：强制区分端到端契约测试（Acceptance Tests）与类级隔离单元测试（Unit Tests）。只要在实现或精炼阶段新拆分出带行为的类或模块，就必须同步补齐纯内存单元测试；并且只测 **public 接口**（禁止对 `private` 方法做耦合测试），为开发者后续安全重构留足空间。
- **独立验证器**：实现提交后，由独立验证器直接对照已批准的设计稿与确切的 Git Commit，核查源码、测试分层与真实运行证据，确认 `conformant` 后才交回人工审阅。

### 3. 自我进化与个人理解偏好策略（`cw learn` & Personal Comprehension Policy）

绝大多数 Agent Skill 都是写死的静态 Prompt，用久了就会和你的工程直觉脱节。CW 通过**个人理解偏好策略**与 **`cw learn`**，让 **Design**、**Implementation** 和 **Walkthrough** 形成可持续学习的反馈闭环：

| 策略文件 / 目录 | 适用阶段 | 主要用途 |
| --- | --- | --- |
| `policies/design.md` 或 `policies/design/*.md` | Design | 设计文档的结构、详略程度、术语与表达方式。 |
| `policies/implementation.md` 或 `policies/implementation/*.md` | Implementation | 跨编程语言的代码可读性与实现风格偏好。 |
| `policies/<lang>.md`、`policies/<lang>[-_]*.md` 或 `policies/implementation/<lang>/*.md` | Implementation | 特定语言的编码习惯与可读性偏好（自动分层发现）。 |
| `policies/walkthrough.md` 或 `policies/walkthrough/*.md` | Walkthrough | 源码讲解的顺序、深度、示例与数据追踪形式。 |

- **持久化个人偏好**：策略以纯 Markdown 文件存放在 `~/.config/comprehension-workflow/`（支持通过环境变量 `CW_PERSONAL_POLICY_DIR` 自定义目录；未配置时使用内置默认标准）。运行 `cw init` 即可初始化默认策略文件，同一台机器上的后续会话会自动分层发现平铺及子目录策略文件，并在进入阶段时显式报告 `loaded_policies`。
- **在开发中持续沉淀（`cw learn`）**：当你在设计审查、代码审阅或导读中发现任何可复用的偏好或教训，只需一句 `cw learn 从上面的反馈中学习`，CW 就会提炼出精确的策略变更 diff 提案（支持单条规则快速追加）；**只有当你明确确认接受后**，策略文件才会被更新，并从下一个切片开始自动生效。

详细说明参见[策略指南](skill/references/personal-comprehension-policy.md)。

### 4. 按需源码导读（On-Demand Walkthrough）

审阅已验证的代码时，你不必硬着头皮读几十个文件的 diff。随时可以针对任意类、方法、数据流或暂存区变更触发 `cw walkthrough <目标>`，直接在对话中获得精简的调试器视角拆解（约 1–1.5 屏）：3–5 个高价值断点、State-Delta 表格、行内注释代码片段、可折叠边缘路径，以及交互式 **Step Into** 追问入口。

源码导读默认只读且直接在对话中呈现（仅在明确要求导出时才写入 Markdown 文件），遵循你的个人导读策略，也可以脱离工作流，独立用于任何现有项目。支持的源码目标参见[源码导读指南](skill/references/walkthrough/walkthrough.md)。

## CW 如何工作

```mermaid
flowchart TD
    design["设计"] --> design_review{"人工设计审核"}
    design_review -->|反馈| design
    design_review -->|批准| requirement_extraction

    subgraph autonomous["设计获批后由 Agent 自主执行"]
        requirement_extraction["提取行为需求"] --> test_preparation["准备测试"]
        test_preparation --> implementation["测试驱动实现"]
        implementation --> verification["独立验证"]
    end

    verification -->|修复| implementation
    verification -->|设计缺陷| design
    verification -->|验证通过| verified_review{"开发者审查已验证的实现"}
    verified_review -.-> walkthrough["源码导读与讲解（可选）"]
    walkthrough -.->|返回审查| verified_review
    verified_review -->|改进| implementation
    verified_review -->|完成| complete(["已完成"])

    design_review -.-> learning["个人策略学习（可选）"]
    verified_review -.-> learning
    walkthrough -.-> learning
```

1. **审核设计。** 从一个范围明确的实现切片（Implementation Slice）开始。Agent 会起草一份高信噪比、易于扫读的 Markdown 设计稿（`v1.md`），包含目标与边界、具体用法示例、外部输入 Schema、按需选型的 Mermaid 图、带职责注释的精简代码骨架、规则契约表以及显式呈现隐含决策的权衡表。你可以直接在磁盘上微调草稿，选择 **Feedback（反馈）**（多轮修订会自动展示精确 `diff`）或 **Approve（批准）**。批准后，该版本即被锁定为本切片的行为契约。
2. **实现与验证。** 设计获批后，Agent 会提取行为需求、准备验收测试、在独立 Git 分支上按 TDD 完成实现，并为新拆分出的、带行为的类补齐单元测试，最后交由独立验证器核查。独立验证会直接对照已批准的设计稿和确切的 Git Commit 校验源码与测试证据；若发现设计缺陷，则退回人工设计审核。
3. **竣工同步与源码导读（可选）。** 验证通过后，若存在结构增量，CW 会按需生成或更新完整独立的 `build-design.md`——包含带状态徽章的 `Structural Delta`（`🟢`/`🔵`/`🟡`/`🔴`）、骨架 `diff`、`<details>` 折叠的未变更章节，以及 1:1 的 `Verification & Coverage` 覆盖矩阵（`✅ Tested` / `⚠️ Not Tested`）。你也可以随时运行 `walkthrough`，在对话中获得调试器视角的追踪与 **Step Into** 深入讲解。
4. **改进或完成。** 如果觉得实现还不够清晰或可以更简洁，可以随时要求在保持已批准契约的前提下进行 **Refine（改进）**，改完后会重新执行独立验证。你可以反复导读和改进，也可以直接 **Finish（完成）**。过程中有价值的通用反馈，还可以随时通过 `cw learn` 沉淀为你的个人理解偏好策略。

## 实战示例：一个切片的完整协作过程

以下是一次真实开发过程的缩影——使用 CW `v0.6.1` 在 [Comprehension-Code](https://github.com/benjis/Comprehension-Code) 中完成 **Ticket 06（双语 Onboarding）** 的全流程。

### 1. 设计对齐 *（人工介入）*
用一条命令开启切片：
> **你：** `$cw start Add bilingual (en/zh) onboarding support and fix multi-line code indentation`
>
> **CW：** 生成 `.comprehension-workflow/.../versions/v1/v1.md`（包含范围边界、YAML Schema、Mermaid 协作图与方法骨架），并暂停等待**人工设计审核**。

你在编辑器里打开 `v1.md`，在写第一行代码前就发现了两个问题：
> **你：** `Feedback: 在 Usage 里补一个终端实际渲染示例，另外把 OnboardCommand#initialize 的参数控制在 5 个以内。`
>
> **CW：** 修订出 `v2.md` 并展示精确 diff。
>
> **你 *（可选）*：** `$cw learn CLI 切片的设计稿必须在 Usage 中给出具体的终端渲染示例。` *（沉淀到 `policies/design.md`，后续所有切片自动生效。）*
>
> **你：** `Approve`

### 2. 实现与独立验证 *（全自动托管 / Auto-Piloted）*
**这一阶段无需你插手。** 设计获批后，CW 会在独立分支上全自动推进：
1. 提取行为需求（`BR-001`–`BR-010`），编写失败的验收测试与单元测试。
2. 按 TDD 完成实现并跑通全部测试，提交代码。
3. 交由**独立验证器**对照 `v2.md` 核查真实源码与测试日志。

确认 `conformant` 后，CW 暂停在**已验证开发审阅（Verified Developer Review）**阶段，将控制权交还给你。

### 3. 审阅、打磨、学习或完成 *（人工介入）*
你重新拿回主导权。在结束切片前，以下操作均按需选用：

- **直接看代码或源码导读 *（可选）*：** 你可以直接查阅改动文件，也可以运行 `$cw walkthrough OnboardCommand#call`，用结构化、类调试器视角读懂代码，而不用硬啃原始 diff。
- **细节打磨 *（可选）*：** 发现 `ruby_zh.yml` 少了版本号后缀？直接运行 `$cw refine 将语言文件重命名为 ruby_v1_zh.yml`——CW 修改后会自动重跑独立验证。
- **沉淀个人偏好 *（可选）*：** 觉得导读解释放在代码块下面不够直观，想改成直接插在对应代码行上方的 `#` 内联注释？执行一次 `$cw learn` 更新 `policies/walkthrough.md`，以后自动按新习惯输出：

![cw learn 学习前后的源码导读对比](images/walkthrough-before-after.png)

- **完成归档：** 确认满意后回复 `Finish`，归档本次切片并同步独立的 `build-design.md`。

*想查看这个切片生成的真实产物？可直接浏览 [Comprehension-Code](https://github.com/benjis/Comprehension-Code) 仓库。*

## 配套项目：Comprehension-Code

如果你希望 AI 生成的代码在风格上天然贴合你的阅读习惯、进一步降低读代码时的理解门槛（Comprehension Barrier），可以搭配使用配套项目 **[Comprehension-Code](https://github.com/benjis/Comprehension-Code)**（*目前仅支持 Ruby*）。

Comprehension-Code 通过一组简洁的风格二选题，帮你生成专属的编码可读性策略文件与 Linter 配置，直接接入 CW 的个人策略目录，让 Agent 从第一行代码起就按你最容易阅读的方式书写。

## 安装（Installation）

你需要 Git、Ruby 3.3、Node.js 22.20 或更新版本，以及能在项目中运行命令的 Coding Agent。

在目标项目目录中通过 Skills CLI 安装 `cw`：

```bash
npx skills add benjis/Comprehension-Workflow --skill cw
```

常用选项：

- **全局安装**（跨项目可用）：`npx skills add benjis/Comprehension-Workflow --skill cw --global`
- **指定特定 Agent**（如 `codex`、`claude-code`、`opencode`）：`npx skills add benjis/Comprehension-Workflow --skill cw --agent codex`
- **锁定到某个发布版本 Tag**：`npx skills add benjis/Comprehension-Workflow@v0.6.2 --skill cw`
- **从本地仓库安装**：`npx skills add /path/to/Comprehension-Workflow --skill cw`

### DeepSeek Harness (DSH)

- **CLI 安装**：`dsh plugin add dsh-comprehension-workflow`
- **DSH Desktop 安装**：前往 **Settings → Plugins → Add plugin**，输入 `dsh-comprehension-workflow` 即可安装。

安装完成后请开启新的 Agent 会话，可运行 `cw version` 确认当前已安装版本。

## 快速开始

在 Codex CLI 或 IDE 扩展中，输入 `$cw` 并按需附加子命令。直接输入 `$cw` 会显示当前状态（无记录时显示 **Not Started**）；如果匹配到多个切片，按提示选择对应切片与工作目录即可。

```text
$cw
$cw init
$cw start 实现幂等退款
$cw status
$cw walkthrough PaymentProcessor#process
$cw walkthrough staged diff
$cw learn 从上面的反馈中学习
```

Claude Code 使用 `/cw`，OpenCode 可使用 `@cw` 显式调用。像 `cw status` 这样的自然对话请求则依赖 Agent 自动匹配 Skill。[Codex 调用说明](https://learn.chatgpt.com/docs/build-skills) · [Claude Code 调用说明](https://code.claude.com/docs/en/skills) · [OpenCode 调用说明](https://opencode.ai/docs/skills/)

## CW 命令

| 对话命令 | 用途 |
| --- | --- |
| `cw` 或 `cw status` | 显示工作流程图或文字进度、当前阶段、可用操作、证据及阻塞原因（含 `build_design` 实时状态）。 |
| `cw start <目标>` | 开始一个新的实现切片。 |
| `cw resume` | 在对应目录中继续已保存的切片。 |
| `cw design` | 在当前状态允许时，起草、修订或继续待处理的设计审核。 |
| `cw refine <改进内容>` | 基于当前已验证版本提出代码改进，并重新执行独立验证。 |
| `cw walkthrough <目标>` | 讲解实际源码，例如 `cw walkthrough TransactionProcessor#process` 或 `cw walkthrough staged diff`。 |
| `cw learn <反馈>` | 根据可复用的反馈，生成一项具体的个人策略更新提案。 |
| `cw policy [design\|implementation\|walkthrough]` | 查看个人策略配置与各阶段生效规则。 |
| `cw init` | 在当前策略目录中初始化缺失的默认策略文件。 |
| `cw version` | 显示当前已安装的 CW 版本号。 |
| `cw help` | 显示命令列表。 |

内置 Ruby CLI 的详细用法参见[交互指南](skill/references/interaction.md)。

## 开发与打包

将本地代码（包含未提交的改动）安装到独立测试项目中验证：

```bash
bin/dev-install ~/Sources/example-project
cat ~/Sources/example-project/.agents/skills/cw-dev/DEV-BUILD
bin/dev-uninstall ~/Sources/example-project
```

再次运行 `bin/dev-install` 会先校验新构建的包，再覆盖更新；查看 `DEV-BUILD` 可确认对应的源码 Commit、分支、工作区状态及内容摘要。在目标项目中开启新会话，在 Codex 中选择 `$cw-dev` 或在 OpenCode 中选择 `@cw-dev` 即可测试本地开发版。

重新构建并校验公开发布包：

```bash
ruby bin/release --build
ruby bin/release --check
```

工作流记录保存在目标项目的 `.comprehension-workflow/` 目录下，对外分享项目前请先检查内容。

## 反馈

欢迎在 [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues) 提交反馈。如果能附上使用的 Agent、运行环境以及可复现的示例，将有助于我们更快定位问题。

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。