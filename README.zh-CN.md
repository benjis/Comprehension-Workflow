# Comprehension Workflow

[English](README.md) · **简体中文**

**让 AI 生成的代码更容易被理解、审查和维护。**

Comprehension Workflow 是一套以开发者理解为核心的 AI 辅助软件开发工作流。它将人工设计审核、测试驱动开发、独立验证、代码改进和按需源码讲解结合起来，帮助开发者理解并掌握 AI 生成的软件。开发者还可以通过 **Personal Comprehension Policy（个人理解偏好策略）** 保存设计、编码和讲解偏好，让后续生成的结果更符合个人习惯。

目标很简单：**保留对重要工程决策的控制，而不用盯着 AI 写出的每一行代码。**

## 工作流程

```mermaid
flowchart TD
    A[选定实现单元] --> B[设计草案]
    B --> C{人工设计审核}
    C -->|澄清或修改| B
    C -->|批准| D[行为需求与验收测试]
    C -.-> P[可选：沉淀设计偏好]
    D --> E[测试先行的代码实现]
    E --> F[独立验证]
    F -->|发现问题| E
    F -->|验证通过| G{开发者选择}
    G -->|审查或讲解| H[源码导读]
    H --> G
    G -->|改进| I[调整代码与测试]
    I --> F
    G -->|完成| J([结束])
```

### 1. 审核设计

先选择一个 **Implementation Slice（实现单元）**：一组边界清晰、能够放在一起理解和审查的行为。

Agent 会生成 **Design Draft（设计草案）**，用 **Structured Behavioral Pseudocode（结构化行为伪代码）**描述关键执行逻辑，并交代重要组件职责、方法契约、数据结构、业务结果、不变量和设计理由。简单任务保持简洁，重要行为则提供足够细节，方便你作出判断。

在设计审核页面，你可以针对草案的具体内容添加批注。选择 **Submit Feedback（提交反馈）**可以提问或要求修改，选择 **Reject with Reason（拒绝并说明原因）**可以要求重新考虑方案，选择 **Approve Design（批准设计）**则接受页面上显示的确切版本。**Approved Design（已批准设计）**随后成为实现与验证所遵循的行为契约。

### 2. 测试先行地实现代码

Agent 从已批准设计中提取可追溯的行为需求，并在实现相应行为之前准备 **Acceptance Tests（验收测试）**。对新增且适合自动化测试的行为，采用 **RED → GREEN → REFACTOR**：

- **验收测试**：检查外部可观察的行为是否符合已批准的契约。
- **单元测试**：检查可独立验证的组件行为，在适用时先写测试再实现。

实现过程遵循已批准设计、项目自身的工程规范，以及你配置的个人代码可读性偏好。

### 3. 独立验证

独立 Agent 或独立验证上下文会检查实际源码、行为需求、测试和相关证据，判断实现是否符合已批准设计。发现问题后需要处理并重新验证；涉及行为契约变化的决定则回到设计审核。

验证结果关联到被检查的源码版本，确保后续代码变化不会沿用旧版本的验证结论。

### 4. 审查、改进或完成

验证通过后，你可以查看实际源码或 Git 差异，再决定下一步：

- **Review / Explain（审查或讲解）**：查看代码如何工作，针对不理解的地方继续提问。
- **Refine（改进）**：调整命名、简化控制流程，或提出其他保持业务行为不变的改进。改动后重新验证。
- **Finish（完成）**：结束当前实现单元。

如果改进过程中的反馈体现出可复用的编码偏好，Agent 可以建议将其保存到 Personal Comprehension Policy，供后续任务使用。

## Personal Comprehension Policy

**Personal Comprehension Policy** 是一组由开发者自行管理的可选 Markdown 文件，用来记录可在未来任务中复用的设计、编码和源码讲解偏好。

| 策略文件 | 适用阶段 | 主要用途 |
| --- | --- | --- |
| `policies/design.md` | Design | 设计文档的结构、详细程度、术语和表达方式。 |
| `policies/implementation.md` | Implementation | 跨编程语言的代码可读性和实现表达偏好。 |
| `policies/ruby.md`（或其他语言策略） | Implementation | 特定语言的编码习惯和可读性偏好。 |
| `policies/walkthrough.md` | Walkthrough | 源码讲解的顺序、深度、示例和执行过程追踪。 |

Agent 会根据当前阶段加载相关策略。设计审核、代码改进和源码讲解中的反馈，都可能形成 **Add（新增）、Clarify（澄清）、Replace（替换）、Consolidate（合并）或 Retire（停用）** 建议。**只有经过开发者明确批准，策略文件才会更新。** 后续任务便可以使用这些持续完善的偏好。

策略使用普通 Markdown 格式，可以在兼容的不同 Coding Agent 环境中复用；不同模型或 Agent 对同一策略的执行效果可能有所差异。

个人策略用于调整表达与代码风格，同时保留项目的行为契约、测试和验证要求。

可以参考[个人策略示例](examples/personal-comprehension-policy/README.md)和[策略说明](.agents/skills/comprehension-workflow/references/personal-comprehension-policy.md)。

## 按需源码导读

独立的 [`comprehension-walkthrough`](.agents/skills/comprehension-walkthrough/SKILL.md) Skill 可以直接用于已有项目，不必先启动完整实现工作流。

你可以让它讲解**文件、方法、选中的代码、Git Commit、Git Diff 或实现单元**。它会阅读相关源码，从职责、方法契约、数据结构、执行路径和具体例子入手，帮助你建立对代码的整体理解。遇到不清楚的地方，可以继续追问，也可以随时调整讲解深度。

源码导读默认只进行检查和讲解。想修改代码时，可以另外提出 Refine 或编辑请求。

例如：

> 帮我讲解 `TransactionProcessor#retry_pending_transactions`，用具体例子展示每笔交易之后余额和 Pending Queue 怎么变化。

> 解释一下我暂存区的 Git Diff，重点说明哪些业务行为和状态发生了变化。

> 用一个简单的输入输出例子解释这段 Ruby 表达式。

## 快速开始

### 环境要求

- Node.js 22.20 或更新版本
- Git
- Ruby 3.3
- 能够在目标项目中执行本地命令的 Coding Agent

### 安装

在目标项目目录中安装完整实现工作流：

```bash
npx skills add benjis/Comprehension-Workflow --skill comprehension-workflow
```

单独安装源码导读：

```bash
npx skills add benjis/Comprehension-Workflow --skill comprehension-walkthrough
```

两个 Skill 可以单独安装，也可以一起安装。使用 Skills CLI 的 `--global` 或 `--agent` 选项指定安装范围及 Agent。安装后开启新的 Agent 会话。

### 开始实现任务

可以直接对 Agent 说：

> 使用 Comprehension Workflow 实现幂等退款。批准设计之前，先说明主要组件、返回结果状态，以及并发重试时的处理逻辑。

### 配置个人偏好

参考[个人策略示例](examples/personal-comprehension-policy/README.md)，建立自己的策略目录，并在 Agent 的命令运行环境中设置：

```bash
export CW_PERSONAL_POLICY_DIR=/absolute/path/to/my-comprehension-policy
```

没有配置个人策略时，工作流会使用内置标准。

### 开发与打包

在仓库检出目录中构建并检查发布用 Skill：

```bash
ruby bin/release --build
ruby bin/release --check
```

项目工作记录保存在 `.comprehension-workflow/` 中，分享或提交之前请先检查内容。

## 反馈与交流

欢迎通过 [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues) 提交问题、建议，以及实际使用时遇到的理解障碍。尽量提供 Agent、运行环境和可复现的例子，避免公开私有源码或敏感项目材料。

---

**理解设计，验证行为，读懂代码，持续降低理解和维护成本。**
