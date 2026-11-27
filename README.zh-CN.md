# Comprehension Workflow

**让 AI 高效开发，让人类真正理解。**

*一套以开发者理解为核心的 AI Coding Implementation Workflow。*

[English](README.md) · **简体中文**

AI Coding Agent 写代码越来越快，但人类理解代码的能力，并没有跟着成倍增长。**Comprehension Workflow 想解决的，就是 AI 开发中最容易被忽略的一环：人怎样真正理解自己交付的软件？**

它让开发者在实现之前理解并批准设计，在实现之后通过真实源码、设计理由和验证证据理解最终结果。中间的需求提取、测试准备、代码实现、理解材料收集和独立验证，主要由 Agent 自动推进。**你只需要重点关注两个环节：实现之前的 Design Review，以及验证之后的 Completion Walkthrough。**

## 开发的瓶颈，正在从写代码转向理解代码

AI Coding Agent 可以快速实现功能、编写测试、重构模块，甚至持续执行相当复杂的任务。代码生成的成本越来越低，但写得快不代表看得懂。Agent 几分钟就能生成上千行代码，工程师仍然需要时间弄清楚其中的行为、假设、技术决定，以及这些改动会怎样影响现有系统。

代码一旦进入生产环境，这个差距就不再只是阅读效率的问题。如果 AI 生成的改动造成数据错误、安全漏洞或业务损失，开发团队仍然需要调查、修复并对系统负责。不能因为 Agent 宣称任务完成、测试全绿，就认为工程师已经完成了必要的判断。**Engineering Sign-off 不是走个形式。你要对代码负责，就得理解自己批准了什么。**

Agent 能持续工作更久、完成更多任务，当然是技术进步，我们也没有理由要求 AI 故意放慢速度。但生成速度的提升，并不会自动提高人类吸收复杂信息的能力。如果开发过程中的决定和变化没有被有意识地保留下来，工程师最后面对的可能只剩一份庞大的 Diff，以及一堆需要重新猜测的实现细节。

### Vibe Coding 能生成软件，但不等于理解软件

Vibe Coding 很适合尝试想法、快速原型和个人实验。在一些场景里，开发者愿意接受对内部实现了解有限所带来的风险，这完全可以是一种合理选择。但如果你需要长期维护系统、处理生产事故，或者对关键业务行为负责，那么仅仅接受 AI 生成的结果就不够了。你需要知道重要决定为什么存在、真实代码怎样工作、哪些行为确实经过验证。

Comprehension Workflow 并不反对 Agent 自主开发。我们只是把一个不能被忽视的工程要求重新放到中心：**真正负责软件的人，需要理解自己交付的软件。**

开发结束后让 AI 解释代码，当然有帮助；但完全依赖事后解释，可能遗漏重要决定，也可能根据最终结果重新组织一套貌似合理的故事。把 Agent 的内部推理全部展示出来，同样不等于帮助人类理解。我们需要的不是更长的文字，而是有结构、与真实源码对应、并且有验证证据支持的理解材料。

**很多 AI Coding Workflow 主要优化任务怎样完成。Comprehension Workflow 则专门优化：开发者怎样理解已经完成的任务。**

## 你主要只需要参与两次

Comprehension Workflow 内部有多个阶段，但日常使用时不需要你逐个管理。你决定这一轮要实现什么，然后主要参与两个 Human Touchpoints。

| 你参与的环节 | 你需要做什么 | Agent 自动完成什么 |
| --- | --- | --- |
| **① Design Review — 实现之前** | 理解设计、提出问题、批准或拒绝，并选择哪些部分需要深入讲解。 | 生成 Design Draft、结构化行为伪代码和设计理由，推荐理解重点，保存你的决定。 |
| **② Completion Walkthrough — 验证之后** | 阅读与真实代码对应的解释和证据，判断自己是否理解到足以签字确认。 | 自动提取需求、准备验收测试、实现、持续 Capture、独立验证，并整理最终 Walkthrough。 |

如果 Implementation 或 Verification 发现必须修改 Approved Design，Workflow 会再次请你审核；遇到无法独立解决的问题，也可能需要你参与。这是必要的保护机制，而不是要求你每走一步都按一次按钮。

```mermaid
flowchart TD
    A["人类选择可理解的 Implementation Slice"]
    B["Agent 生成 Design Draft 和行为伪代码"]
    C{"① Human Design Review"}
    D["自动提取 Behavioral Requirements"]
    E["准备 Acceptance Tests"]
    F["Implementation + Incremental Capture"]
    G["Independent Verification"]
    H{"Verification Result"}
    I["② Code-Aligned Completion Walkthrough"]
    A --> B --> C
    C -->|Approve| D
    C -->|Clarification| C
    C -->|Reject| B
    D --> E --> F --> G --> H
    H -->|Conformant| I
    H -->|Repair Needed| F
    H -->|Design Defect| B
```

### 两个 Human Touchpoints 长什么样？

**Design Review：** 在浏览器里阅读 Structured Behavioral Pseudocode 和 Design Rationale，选择 *Walkthrough / Summary / Agent-managed*，再决定批准、澄清或拒绝。

<!-- 截图位置：将下面的占位说明替换为
![Comprehension Workflow 设计审核与理解重点选择](docs/images/design-review-zh-CN.png)
-->

> **截图预留 — 中文 Design Review。** 将 `docs/images/design-review-zh-CN.png` 放在这里。

**Completion Walkthrough：** 在真实代码旁边查看设计依据、实现解释、必要时出现的 Implementation Discoveries，以及 Independent Verification 提供的证据。

<!-- 截图位置：将下面的占位说明替换为
![Comprehension Workflow 源码对齐的完成讲解](docs/images/completion-walkthrough-zh-CN.png)
-->

> **截图预留 — 中文 Completion Walkthrough。** 将 `docs/images/completion-walkthrough-zh-CN.png` 放在这里。

## 和普通 AI Coding Workflow 有什么不同？

| 常见的 AI Coding 方式 | Comprehension Workflow |
| --- | --- |
| 描述任务，等待 Agent 交付。 | 先选定自己能够理解的工作范围，并批准设计。 |
| 查看高层计划或 Specification。 | 用 **Structured Behavioral Pseudocode** 展示主要执行逻辑与设计决定。 |
| 面对最终 Diff 时再判断哪里重要。 | 代码生成前就选择 Comprehension Focus。 |
| 实现和测试在开放式任务中逐渐形成。 | 从 Approved Design 提取需求，并先准备 Acceptance Tests。 |
| 事后让 AI 总结实现。 | Implementation 过程中持续收集解释，并与真实源码绑定。 |
| 主要通过测试是否通过判断完成情况。 | 独立检查 Design Conformance 和具体行为证据。 |
| 最后收到 Diff 和修改摘要。 | 得到按自己关注重点组织的 Code-Aligned Walkthrough。 |

我们并不是想多增加几份文档。**我们的区别是：把“开发者是否真正理解实现结果”，当作 Implementation Workflow 需要认真交付的成果。**

## 可以直接接入你现有的开发流程

你不需要放弃习惯使用的 Brainstorming、Requirements Discovery、Spec 或 Project Planning 工具。可以先用它们反复提问、澄清需求、挑战假设，整理清楚 Feature，再把工作拆成几个 Implementation Tickets。然后选择其中一个范围清晰、自己有能力理解的 Ticket，交给 Comprehension Workflow 作为一个 **Implementation Slice**。

```text
Brainstorming / Requirements Discovery
                  |
                  v
           Feature Requirements
                  |
                  v
          Implementation Tickets
                  |
             选择一个 Ticket
                  |
                  v
          Comprehension Workflow
            Design -> Implement
            Verify -> Understand
```

你也可以直接从一个明确的开发任务开始，不一定要有上游 Planning Workflow。Comprehension Workflow 会为这一片工作生成 Design Draft，帮助你明确主要行为和重要设计理由。**我们不打算取代前期的产品探索和需求规划，而是专注于一个具体功能从设计、实现、验证到理解的全过程。**

## Workflow 内部怎样运行？

### 1. 由人决定 Implementation Slice 的范围

一个 Slice 可以是单个函数，也可以涉及几个协作的模块，关键是它形成一个相对完整、可理解的行为单元。Agent 可以建议如何划分，但最终由你决定这一轮准备吸收多少新的知识。**我们控制的不是代码行数，而是每次开发给人带来的 Mental Model Delta。**

### 2. Agent 准备设计，人类审核

Agent 先生成结构化 Design Draft，解释功能目标、关键概念、组件职责、数据契约、重要 Rationale 和行为约束。其中一个核心设计是 **Structured Behavioral Pseudocode**：它不是“创建一个 Service”“处理 Retry”这样的模糊计划，而是以人类能阅读的方式展示主要接口、执行顺序、判断条件、状态变化和失败路径。你不必等生产代码写出来，就能理解它打算怎样工作。

重要逻辑会组织成 Logical Blocks，并与 Design Rationales 对应。在 Browser Review 中，你可以为每一部分选择 **Walkthrough**（深入讲解）、**Summary**（只看要点）或 **Agent-managed**（不需要详细讲解）。之后可以 **Approve** 当前精确的设计版本、要求 **Clarification**，或 **Reject with Reason** 让 Agent 修改后重新提交。**这一步的目标是在代码出现之前，就建立起对重要设计决定的理解。**

### 3. 自动提取 Requirements，提前准备 Acceptance Tests

设计获批后，Workflow 会从 Approved Design 自动提取 Behavioral Requirements，准备 Acceptance Tests，然后才开始实现。这里借鉴了 Test-Driven Development 的思路，但并不要求每个内部方法都先写 Unit Test。我们更强调 **Behavior-Driven、Acceptance-First Implementation**：先确定功能承诺什么行为、什么时候成功或失败、如何验证，再让代码满足这些约定。正常情况下，这两步不需要额外的人类审批。

### 4. Implementation 同步 Capture 理解材料

Agent 按照 Approved Design 实现代码，并持续收集重要代码位置、实现解释、示例，以及它们与 Design Rationale 的关系。**这些材料来自实际 Implementation 过程，而不是任务结束后凭记忆重新描述。** Capture 会与 Source Content 关联；如果文件发生变化，过时的解释可以被识别并重新核对，避免最终 Walkthrough 引用已经失效的实现。

如果 Agent 发现了一项不改变 Approved Design、但值得开发者理解的新技术决定，可以登记为 `IMPL-*` Discovery，交由后续 Capture、Verification 和 Walkthrough 处理。如果发现的是需要修改对外行为或设计契约的缺陷，则必须返回 Design，重新由人类批准。**兼容的新实现知识应该被解释；改变设计的决定必须重新得到批准。** 没有新 Discovery 也是完全正常的结果。

### 5. Independent Verification 检查实际结果

Agent 说“完成了”，不等于 Workflow 已经确认实现符合要求。Independent Verification 会对照真实源码、Approved Design、Requirements、Acceptance Tests 和支持证据进行检查，并给出四类主要结果：**Conformant**（进入 Completion）、**Repair Needed**（返回实现并重新验证）、**Design Defect**（返回设计审核）或 **Unresolved**（需要人类解决）。

验证还会针对重要 Focus Targets 区分 **Directly Tested**、**Verified Another Way** 和 **Uncovered**。整个 Test Suite 通过，并不能自动证明某个重要的并发行为已经得到直接测试。我们希望最终的理解不仅有解释，也有能被核对的证据。

### 6. Completion Walkthrough 解释真实交付

通过 Functional Verification 后，Workflow 会根据你在 Design Review 时选择的 Focus，提供 Code-Aligned Completion Walkthrough。你可以沿着一条明确的线索阅读：**Approved Pseudocode → Actual Source Code → Design Rationale → Implementation Explanation → Verification Evidence**。重要的 Compatible Discoveries 会在适用时出现；缺失、过时或未经验证的解释则明确标记为 Comprehension Gaps。

这里我们刻意区分 **Functional Conformance**（代码是否符合设计）和 **Comprehension Delivery**（可靠的解释与证据是否已经交付）。即使实现通过验证，也不代表人已经完全理解。Workflow 为你提供作出判断的材料，但不会替你宣称“我已经理解，可以签字确认”。

## 开始使用

**当前版本：0.2.0 · 正在进行正式发布前验证。**

运行环境：Ruby 3.3、Bundler，以及兼容的 Coding Agent 环境。在 Comprehension Workflow 源码目录中执行：

```bash
bundle install
ruby bin/release
```

安装完成后，启动一个新的 Coding Agent Session，让它加载安装的 Skill，然后描述你希望实现的工作。例如：

> 使用 Comprehension Workflow 实现一个支持幂等性的退款功能。我希望先理解并发控制和数据一致性的关键决定，再决定是否批准设计。

你可以直接提供已有 Ticket，也可以从明确的小任务开始。Agent 会推进正常开发流程，并在需要你参与时呈现相应的 Review 页面。**核心功能已经通过自动化测试，但安装版 End-to-End Dogfooding 仍在验证中；Browser Review 的生命周期和 Agent 在 Human Decision 后的恢复，是正式发布前必须确认的部分。**

## 刻意保持专注

Comprehension Workflow 不会擅自决定你的 Feature 范围、强迫你理解每一行代码、取代上游需求发现工具，也不承诺 AI 生成的软件绝不会出错。它以 Ruby Controller 和 Agent Skills 为基础，核心流程尽量不依赖某一家 Coding Agent。Workflow Artifacts 保存在项目的 `.comprehension-workflow/` 下，默认不提交到 Git。

**我们不想让 AI 写得更慢。我们想让人类的理解，不再被 AI 的开发速度远远甩在后面。**

---

*AI 让代码生成越来越容易。而理解、验证并对软件负责，始终是工程开发不可缺少的一部分。*
