# Comprehension Workflow

[English](README.md) · **简体中文**

**让 AI 生成的代码更容易被理解、审查和维护。**

如果开发者说不清生成的代码做了什么、为什么这样写，就很难真正对它负责。Comprehension Workflow（CW）在关键节点建立清晰的人机协作机制，让开发者始终掌控设计与代码。

## 我们的信念（What We Believe）

**代码生成不再是主要瓶颈，理解代码正在成为新的瓶颈。**

AI Coding Agent 生成代码的速度，已经远远超过人类理解代码的速度。随着生成越来越快，AI 能够产出的代码，与开发者能够真正理解、审查、维护并为之负责的代码之间，正在形成越来越大的鸿沟。

我们相信：

- **人类的理解能力，无法随着 AI 的代码生成速度同步增长。**
- **理解应该贯穿整个软件开发过程，而不是等代码写完后再补解释。**
- **AI 生成的代码应该在设计上就容易理解，而不是依赖事后解释来弥补复杂性。**
- **源码讲解不应该只是复述代码做了什么，更应该帮助开发者建立心智模型、看清运行过程。**
- **开发者应该理解自己负责的代码背后的设计决策与取舍。**
- **每个人的理解方式都不同。AI 辅助开发应该适应开发者，而不是要求开发者适应 AI。**

Comprehension Workflow 将这些理念融入实际开发流程：开发者先审查并批准清晰易懂的设计，AI Agent 根据批准的设计实现并独立验证代码，开发者则可以随时阅读、导读、提问或改进实际源码。

**AI 负责生成代码，人类仍然需要理解代码。**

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

1. **审核设计。** 从一个范围明确的实现切片（Implementation Slice）开始。Agent 会起草一份直白易读的 Markdown 设计稿（`v1.md`），包含目标与边界、用法示例、Mermaid 调用链图与精简代码骨架、关键规则及权衡取舍。你可以直接在磁盘上微调草稿，选择 **Feedback（反馈）**（多轮修订自动展示精确 `diff`）或 **Approve（批准）**。批准后，该版本即锁定为本切片的行为契约。
2. **实现与验证。** 设计获批后，Agent 会提取行为需求、准备验收测试、在独立 Git 分支上按 TDD 完成实现并提交代码，最后交由独立验证器核查。独立验证会直接对照已批准的设计稿和确切的 Git Commit 校验源码与测试证据；若发现设计缺陷，则退回人工设计审核。
3. **源码导读与理解（可选）。** 通过可视化、类似调试器视角的讲解深入实际源码——结合 Mermaid 心智模型、分步数据变形追踪与带旁注的代码拆解，按你的提问随时展开细节。源码导读会遵循你的个人偏好，也可以脱离工作流独立用于任何现有项目。
4. **改进或完成。** 如果觉得实现还不够清晰或可以更简洁，可以随时要求在保持已批准契约的前提下进行 **Refine（改进）**，改完后会重新执行独立验证。你可以反复导读和改进，也可以直接 **Finish（完成）**。过程中有价值的通用反馈，还可以沉淀为你的个人理解偏好策略。

## 安装（Installation）

你需要 Git、Ruby 3.3、Node.js 22.20 或更新版本，以及能在项目中运行命令的 Coding Agent。

在目标项目目录中通过 Skills CLI 安装 `cw`：

```bash
npx skills add benjis/Comprehension-Workflow --skill cw
```

常用选项：

- **全局安装**（跨项目可用）：`npx skills add benjis/Comprehension-Workflow --skill cw --global`
- **指定特定 Agent**（如 `codex`、`claude-code`、`opencode`）：`npx skills add benjis/Comprehension-Workflow --skill cw --agent codex`
- **锁定发布版本 Tag**：`npx skills add benjis/Comprehension-Workflow@v0.6.0 --skill cw`
- **从本地仓库安装**：`npx skills add /path/to/Comprehension-Workflow --skill cw`

安装完成后请开启新的 Agent 会话，可运行 `cw version` 确认当前已安装版本。

## 快速开始

在 Codex CLI 或 IDE 扩展中，输入 `$cw` 并按需附加子命令。直接输入 `$cw` 会显示当前状态（无记录时显示 **Not Started**）；如果匹配到多个切片，按提示选择对应切片与工作目录即可。

```text
$cw
$cw start 实现幂等退款
$cw status
$cw walkthrough PaymentProcessor#process
$cw learn 从上面的反馈中学习
```

Claude Code 使用 `/cw`，OpenCode 可使用 `@cw` 显式调用。像 `cw status` 这样的自然对话请求则依赖 Agent 自动匹配 Skill。[Codex 调用说明](https://learn.chatgpt.com/docs/build-skills) · [Claude Code 调用说明](https://code.claude.com/docs/en/skills) · [OpenCode 调用说明](https://opencode.ai/docs/skills/)

## CW 命令

| 对话命令 | 用途 |
| --- | --- |
| `cw` 或 `cw status` | 显示工作流程图或文字进度、当前阶段、可用操作、证据及阻塞原因。 |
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

## 个人理解偏好策略（Personal Comprehension Policy）

个人理解偏好策略通过可选的 Markdown 文件，持久化记录你可复用的阅读与编码偏好。

| 策略文件 | 适用阶段 | 主要用途 |
| --- | --- | --- |
| `policies/design.md` | Design | 设计文档的结构、详略程度、术语与表达方式。 |
| `policies/implementation.md` | Implementation | 跨编程语言的代码可读性与实现风格偏好。 |
| `policies/ruby.md`（或其他语言策略） | Implementation | 特定语言的编码习惯与可读性偏好。 |
| `policies/walkthrough.md` | Walkthrough | 源码讲解的顺序、深度、示例与数据追踪形式。 |

运行 `cw init` 会在 `~/.config/comprehension-workflow/` 下创建初始策略文件（已有文件会被保留），同一台机器上的后续会话会自动发现该目录。可用 `cw policy` 查看当前配置，或用 `cw policy design` 查看设计规则。

如需使用自定义目录，在 Agent 的运行环境中设置 `CW_PERSONAL_POLICY_DIR` 即可（优先级高于默认目录）。未配置个人策略时，CW 会使用内置默认标准。如果想把某条反馈沉淀为长期规则，运行 `cw learn 从上面的设计反馈中学习`——只有当你明确接受精确的 diff 提案后，策略文件才会被修改。

参见[策略指南](skill/references/personal-comprehension-policy.md)与[示例](examples/personal-comprehension-policy/README.md)。

## 按需源码导读

在 Codex 中，使用 `$cw walkthrough <目标>` 即可讲解工作流切片或任意现有项目的源码。源码导读默认只读。

```text
$cw walkthrough PaymentProcessor#process
$cw walkthrough staged diff
```

支持的源码目标参见[源码导读指南](skill/references/walkthrough/walkthrough.md)。

## 开发与打包

将本地代码（包含未提交的改动）安装到独立测试项目中验证：

```bash
bin/dev-install ~/Sources/example-project
cat ~/Sources/example-project/.agents/skills/cw-dev/DEV-BUILD
bin/dev-uninstall ~/Sources/example-project
```

再次运行 `bin/dev-install` 会先校验新构建的包再覆盖更新；查看 `DEV-BUILD` 可确认对应的源码 Commit、分支、工作区状态及内容摘要。在目标项目中开启新会话，在 Codex 中选择 `$cw-dev` 或在 OpenCode 中选择 `@cw-dev` 即可测试本地开发版。

重新构建并校验公开发布包：

```bash
ruby bin/release --build
ruby bin/release --check
```

工作流记录保存在目标项目的 `.comprehension-workflow/` 目录下，对外分享项目前请先检查内容。

## 反馈

欢迎在 [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues) 提交反馈。如果能附上使用的 Agent、运行环境以及可复现的示例，将有助于我们更快定位问题。