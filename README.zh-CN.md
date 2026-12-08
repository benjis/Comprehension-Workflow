# Comprehension Workflow

[English](README.md) · **简体中文**

**让 AI 生成的代码更容易被理解、审查和维护。**

如果开发者说不清生成的代码做了什么、为什么这样做，就很难对它负责。Comprehension Workflow（CW）让开发者在关键环节理解进展并参与决策。

## 我们的信念（What We Believe）

**代码生成不再是主要瓶颈，理解代码正在成为新的瓶颈。**

AI Coding Agent 生成代码的速度，已经远远超过人类理解代码的速度。随着代码生成越来越快，AI 能够产出的代码，与开发者能够真正理解、审查、维护并为之负责的代码之间，正在形成越来越大的差距。

我们相信：

- **人类的理解能力，无法随着 AI 的代码生成速度同步增长。**
- **理解应该贯穿整个软件开发过程，而不是等代码生成完毕后再补上解释。**
- **AI 生成的代码应该在设计上就容易理解，而不是依赖额外的解释来弥补复杂性。**
- **源码讲解不应该只是描述代码做了什么，更应该帮助开发者理解它为什么这样设计、如何运行。**
- **开发者应该理解自己负责的代码背后的设计决策与取舍。**
- **每个人的理解方式都不同。AI 辅助开发应该适应开发者，而不是要求开发者适应 AI。**

Comprehension Workflow 将这些理念融入实际开发流程：开发者先审查并批准能够理解的设计，AI Agent 根据批准的设计实现并验证代码，开发者则可以随时阅读、提问、深入理解或改进实际源码。

**AI 负责生成代码，人类仍然需要理解代码。**

## CW 如何工作

```mermaid
flowchart TD
    design["设计"] --> design_review{"人工设计审核"}
    design_review -->|澄清或拒绝| design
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

1. **审核设计。** 先选择一个范围明确的实现单元。Agent 会起草行为、方法契约、数据结构和关键取舍。你可以在浏览器里批注，选择 **Submit Feedback（提交反馈）**、**Reject with Reason（拒绝并说明原因）**或 **Approve Design（批准设计）**。批准后，这一版草案成为实现单元的行为契约。
2. **实现与验证。** 设计获批后，Agent 会提取需求、准备验收测试、按测试驱动开发完成实现，然后进行独立验证。验收测试检查外部可观察的行为，适用时单元测试检查组件行为。独立验证会检查实现是否符合已批准的设计，并将结果关联到具体源码版本。发现设计缺陷时，返回人工设计审核。
3. **源码导读与理解（可选）。** 通过 AI 引导的源码讲解，深入了解实际代码的职责、方法契约、执行路径、状态变化，以及设计决策如何体现在实现中。你可以随时提问，根据自己的理解程度逐步深入。讲解可以适应你的个人理解偏好，也可以脱离完整工作流，独立用于任何现有代码项目。
4. **改进或完成。** 如果实现难以理解，或者存在可以简化的地方，可以提出改进要求，在保持已批准行为契约的前提下优化代码，并再次进行独立验证。你可以反复讲解和改进，也可以跳过讲解，直接完成已验证的实现。可复用的反馈还可以进一步沉淀为个人理解偏好策略。

## 快速开始

你需要 Git、Ruby 3.3、Node.js 22.20 或更新版本，以及能在项目中运行命令的 Coding Agent。

在目标项目目录中安装 `cw`。

```bash
npx skills add benjis/Comprehension-Workflow --skill cw
```

使用 `--global` 在用户范围内安装，或用 `--agent` 选择 Agent。如需从本地检出目录安装，将 `benjis/Comprehension-Workflow` 替换为该目录的路径。安装后开启新的 Agent 会话。

在 Codex CLI 或 IDE 扩展中，选择 `$cw` Skill，可以在后面加上命令。只输入 `$cw` 会显示状态。没有记录时显示 **Not Started（未开始）**。如果有多个匹配的实现单元，请选择对应的单元和检出目录。

```text
$cw
$cw start 实现幂等退款
$cw status
$cw walkthrough PaymentProcessor#process
$cw learn 从上面的反馈中学习
```

Claude Code 使用 `/cw`，OpenCode 的文档说明可以用 `@cw` 显式选择 Skill。像 `cw status` 这样的普通对话请求依赖 Agent 自动选择 Skill。[Codex 调用说明](https://learn.chatgpt.com/docs/build-skills) · [Claude Code 调用说明](https://code.claude.com/docs/en/skills) · [OpenCode 调用说明](https://opencode.ai/docs/skills/)

## CW 命令

| 对话命令 | 用途 |
| --- | --- |
| `cw` 或 `cw status` | 显示工作流程图或文字列表、当前阶段、可用操作、证据和阻塞原因。 |
| `cw start <目标>` | 开始新的实现单元。 |
| `cw resume` | 在对应的检出目录中继续已保存的实现单元。 |
| `cw design` | 在当前状态允许时起草或修订设计，也可以重新打开待处理的设计审核。 |
| `cw refine <改进内容>` | 从仍开放的实现单元的已验证基线出发进行改进，并重新验证源码。 |
| `cw walkthrough <目标>` | 讲解实际源码，例如 `cw walkthrough TransactionProcessor#process` 或 `cw walkthrough staged diff`。 |
| `cw learn <反馈>` | 根据可复用的反馈提出一项具体的个人策略修改。 |
| `cw policy [design\|implementation\|walkthrough]` | 查看个人策略配置，也可以查看指定阶段的规则。 |
| `cw init` | 在当前策略目录中创建缺少的初始文件。 |
| `cw help` | 显示命令列表。 |

打包的 Ruby CLI 用法见[交互指南](skill/references/interaction.md)。

## 个人理解偏好策略（Personal Comprehension Policy）

个人理解偏好策略用可选的 Markdown 文件记录可以重复使用的偏好。

| 策略文件 | 适用阶段 | 主要用途 |
| --- | --- | --- |
| `policies/design.md` | Design | 设计文档的结构、详细程度、术语和表达方式。 |
| `policies/implementation.md` | Implementation | 跨编程语言的代码可读性和实现表达偏好。 |
| `policies/ruby.md`（或其他语言策略） | Implementation | 特定语言的编码习惯和可读性偏好。 |
| `policies/walkthrough.md` | Walkthrough | 源码讲解的顺序、深度、示例和执行过程追踪。 |

输入 `cw init`，在 `~/.config/comprehension-workflow/` 中创建初始策略文件。已有文件会保留，同一台机器上的后续会话会自动找到该目录。用 `cw policy` 查看当前目录，或用 `cw policy design` 查看设计规则。

如需使用其他目录，在 Agent 的命令运行环境中设置 `CW_PERSONAL_POLICY_DIR` 即可。该设置优先于默认目录。没有个人策略时，工作流会使用内置标准。如果想从设计反馈中提炼可复用的规则，可以输入 `cw learn 从上面的设计反馈中学习`。只有你明确接受了具体修改，策略文件才会更新。

参见[策略指南](skill/references/personal-comprehension-policy.md)和[示例](examples/personal-comprehension-policy/README.md)。

## 按需源码导读

在 Codex 中，用 `$cw walkthrough <目标>` 讲解实现单元或现有项目中的源码。源码导读默认只读。

```text
$cw walkthrough PaymentProcessor#process
$cw walkthrough staged diff
```

支持的源码目标见[源码导读指南](skill/references/walkthrough.md)。

## 开发与打包

```bash
ruby bin/release --build
ruby bin/release --check
```

项目工作记录保存在目标项目的 `.comprehension-workflow/` 中。分享前请先检查内容。

## 反馈

欢迎在 [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues) 提交反馈。如果有帮助，请提供 Agent、运行环境和可复现的例子。
