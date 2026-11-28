# Comprehension Workflow — Human Comprehension MVP 规划与 Codex 交接

> **Core Feature Development Complete · Release Validation Pending**
>
> **用途：** 记录 MVP 核心能力、产品边界和发布验收。首次 MVP 使用本地一次性 Ruby Browser Review，生成的 Workflow Artifacts 仅保存在本地。
>
> **语言约定：** 中文自然表达，保留必要的英文工程术语。优先用例子让读者建立 Mental Model，而非堆叠术语。
> **重要提示：** 本文不是 Approved Design，不是要求 Codex 一次性实现，也不是将所有建议视为固定技术方案。

---

## 0. 给 Codex 的阅读与执行说明

请先阅读全文，了解产品目标、现有 Workflow、各工作包之间的关系，以及已确定的产品决定。**不要直接从本文开始实现全部功能。**

1. **保留现有 Core Loop。** 当前 Comprehension Workflow 已有 Design Draft → Human Review/Approval → Requirements → Acceptance Tests → Implementation → Independent Verification → Completion，并已独立完成 Slugifier Dogfooding 和基础 Integrity Hardening。后续功能在这个基础上迭代。
2. **尊重人类选择 Slice 的权利。** 下文的 Workstream 是概念工作包，**不是**强制的 Implementation Slice。候选小 Slice 只是给人类参考。由开发者决定每次实际启动的范围与大小；不要自动进行 Feature Planning、Conceptual Slice Planning 或强制分片。
3. **区分产品开发与发布验收。** 当前维护使用 Direct Codex Development。安装后的 Dogfooding 使用 Comprehension Workflow 跑完人类选定的 Slice，并以该 Slice 的 Approved Design 为实现契约。
4. **主动提出更好的设计。** 本文中标记“已决定”的内容代表已达成的产品约束；标记“建议／候选／待细化”的内容允许 Codex 在具体设计中提出替代方案，并解释为什么更容易理解或更可靠，等待人类决定。
5. **Human Comprehension First。** 成功标准不是产出更多 JSON、Log、Test Count 或链接，而是让开发者能把已理解的 Design Mental Model 对应到最终真实代码。为了减少人类理解成本，可以合理增加 Agent 的分析工作和 Token 消耗。
6. **保持自然中文。** 设计理由尽量使用“之前的问题 → 选择的设计 → 具体可观察的结果”与具体例子。不要使用读者必须反复翻译的生硬术语。
7. **当前旧的 `implementation-slice-summary` v1.0 尚未获批。** 旧目标偏向 Execution Report，暂缓实现；不要假定可以直接 Approve 或沿用它的范围。未来的导读目标需要建立在 Focus、Policy 和 Design-to-Code Mapping 之上。

---

## 1. 产品定位：这就是 Release 范围

### 1.1 核心目标

Comprehension Workflow 是一个 **以人类理解为中心的 Implementation Slice Loop**，目标是缩小 Coding Agent 快速生成代码与人类较慢建立 Mental Model 之间的差距。

开发者并不需要亲自经历每一次 Agent 编码迭代，更不需要理解所有 Boilerplate。开发者需要：

- 在 Design Review 时理解“要做什么、为什么、主要行为如何发生”，形成可批准的 Mental Model；
- 主动指明哪些设计逻辑希望在 Implementation 后看到真实源码导读；
- 把日常 Defensive Programming、普通 Logging、简单 Refactoring 等交给 Agent；
- 在 Implementation 出现原设计未描述的重要实现决定时，由 Policy 自动发现并要求解释；
- 最终把批准的 Pseudocode、关键 Design Rationale、真实代码、具体例子以及验证覆盖连接起来。

### 1.2 用“1 → 10”说明 Comprehension Gap

- 人类起初在 **1**：知道自己的需求；
- 经过 Design Draft 在 **2**：理解拟议设计；
- 澄清问题、调整 Focus 并批准设计，到 **3**；
- Agent 自主实现，从 **3** 快速到 **10**；
- 人类不必逐步理解全部 **4、5、6、7、8、9**，但系统应精选足以重建主要 Mental Model 的步骤，例如 **5、7、8、9**，让人类理解最终代码与当初批准设计之间的主要连接。

**目标是关键理解缺口的覆盖，而不是源码行数或实现过程的完整复述。**

### 1.3 有意不纳入 Release 的能力

Release 的完整产品边界是 **一个人类自己选择大小的 Implementation Slice Core Loop**，而不是完整项目规划平台。

**不要求开发：**

- 自动 Feature Planning；
- 自动 Conceptual Slice 拆分；
- 自动确定最佳 Implementation Slice Size；
- Ticket / Backlog Planning 平台；
- 多 Agent 编排、Agent Adapter、常驻或远程 Browser 服务；
- 离线 Focus 与 Approval 的 JSON 导出/导入替代流程；
- 通过 Git 分享生成的 Workflow Artifacts 或支持团队间的 Artifact 协作。

MVP 使用现有的一次性 Ruby loopback Review Server，分别呈现 Human Design Review 与 Completion Review。它只服务本次本地浏览器审查，无需 Coding Agent 专用 Adapter。

`.comprehension-workflow/` 下的 Design Draft、决策、Focus Selections、Implementation Attempts、Capture Journals、Verification Reports、Completion Records 和其他生成记录应持久保存在本地并保持 Git-ignored。待 Artifact 结构与团队流程在真实项目中验证后，再讨论 Git 分享。自动测试用临时项目或 `spec/fixtures/` 中独立的合成夹具建立所需状态。

开发者可以使用现有 Ticket / Spec / Planning 工具先确定想做的工作，然后用 Comprehension Workflow 运行该 Slice。**Slice 大小由人类决定**：同一范围在不同开发者眼中可能是一个 Implementation Slice，也可能是一个更大的 Conceptual Workstream，系统不应强迫一致。

如果本文的各能力交付并经过真实开发验证，就可作为首次 Release 的候选标准，不需要先增加上述 Planning 功能。

---

## 2. 已有基础：不应推翻的 Core Loop

当前已有：

1. Implementation Slice 的显式选择、创建、恢复及 Artifact 持久化；
2. Design Draft，包含 Purpose、New Concepts & Responsibilities、Data Structures、Design Rationale、Structured Behavioral Pseudocode、Critical Invariants；
3. Human Review：Approve、Clarification Required、Reject with Reason；Approval 绑定具体 Design Version 与内容 SHA；
4. Requirement Extraction、Acceptance Test Preparation；
5. Implementation 和基于真实运行证据的 Independent Verification；
6. Repair / Design Defect 等路径及 Completion；
7. Integrity Hardening（候选源码与执行证据关联、历史恢复检查、Create/Resume、完成后写入控制、序号防复用等）。

Slugifier 是已完成的独立 Dogfooding 案例。早期设计的重音处理在 Design Review 被拒绝，修订后支持 `Café 42 → cafe-42`。另一次 Focus Dogfooding 在 Independent Verification 发现 UTF-7 转换边界，记录 Design Defect 并返回 Design。两段历史作为人工对照，新发布验收在全新的项目中执行。

---

## 3. 已确认的跨工作包原则

### 3.1 Policy、Human Focus 与实际实现的关系

- Policy 根据语义类别、Examples 和项目偏好，**预填充 Design Review 的推荐理解等级**；
- 人类可直接调整等级，取消 Policy 推荐或新增关注点；
- 人类 Focus 在 Design Review 中选定，并随批准的 Design 一起持久化；Focus 本身**不是**业务行为 Contract，不需要额外审批；
- MVP **不建设 Approval 后的人工 Focus 编辑流程**；
- Agent 在 Implementation 期间重新应用 Policy。原设计没有预见的重要新实现机制/决定，应**自动升级并纳入导读**，即使人类没有预先选择，或原选择较低；
- 只有出现**新的事实**才重新提升此前被人类取消的关注点，不能机械重放原 Policy 默认值覆盖人类选择；
- 如果新发现**改变或违背** Approved Design 的业务行为、关键约束或重要架构契约，必须走既有 Design Defect / Review 路径。不能用“完成后解释”替代授权；
- 所有等级仍要满足原有测试和正确性要求。Agent Managed 只是少占用人类的理解带宽，不是少测试。

### 3.2 三种理解等级

| Level | 人类需要看到什么 | Implementation 应保存什么 | Completion 中怎样出现 |
|---|---|---|---|
| `walkthrough` | Approved Pseudocode 对真实源码、技术解释、关键理由、例子、测试覆盖 | 设计 Block → 真实源码位置、关键实现选择、Rationale 对应、可验证例子 | 重点左右对照导读 |
| `summary` | 具体行为、由谁负责、实现方式及重要限制 | 简要行为和实现方式、源码引用（必要时） | 简短摘要，不默认展开源码 |
| `agent_managed` | 通常无需关注 | 仍保存必要的正常 Implementation / Verification 记录；不强制生成详细解释 | 默认不显示；异常、新风险或 Design Drift 需 surfacing |

三种 Level 决定**讲解深度**，不决定 Agent 是否能够实现，也不覆盖既有 Approval / Verification Contract。

### 3.3 Design Rationale 与 Logical Block

- Design Rationale 每条有稳定可追踪的 Rationale ID；
- Pseudocode 分成有稳定可追踪的 Logical Block ID；
- **Human Focus Selection 的主要单位是 Logical Block**；
- 一个 Block 可关联多个 Rationale；一个 Rationale 也可关联多个 Block；
- 不把 Rationale 作为最终导读中独立、重复的一章。**在对应的真实 Implementation Code 旁解释它的 Why**；
- 有多个 Rationale 时逐一显示；没有 Rationale 时主要解释源码如何实现该行为；
- 人类如有针对某个 Rationale 的特别问题，可以附在关联 Block 上，而不必制造一套单独的选择机制。

### 3.4 Logical Block 的边界

- 由 Agent 依据**逻辑目的/职责**对 Structured Behavioral Pseudocode 分组；
- 单个 Block 只属于**一个设计组件／Namespace**，不跨组件；
- 一个 Method 即使有 50 行 Pseudocode，也可以拆成多个 Logical Blocks，例如 Input Validation、读取数据、核心业务计算、并发保护、保存；
- 重要业务行为可以细分多个步骤，普通重复 Defensive Checks 可以合并；
- **多个 Blocks 可以共同实现跨组件的较大业务行为**，导读可以沿业务流程连续展示；
- 不按固定行数、实际 Ruby 方法数或文件数硬性分块；
- ID 与准确的 Design Version/内容关联。设计改版时不得把语义已改变的 Block 静默视为旧 Block。具体如何保留、重建 ID 可由后续 Design 提案。

### 3.5 Implementation 中的新关注点

- Design 中已有的 Block 使用 Design Block ID；
- Implementation 新发现、且不属于原有独立 Design Block 的重要实现选择，使用单独 Implementation Focus ID（如 `IMPL-001`；ID 格式只是建议）；
- 尽量关联受影响的 Design Block，并明确注明“Implementation 才出现的新决定”，不能伪称 Approved Design 原本已包含它；
- 对**符合原契约的新技术选择**，按 Policy 自动决定需 Walkthrough 还是 Summary；
- 对**改变契约的新需求或矛盾**，回到 Design Review，而非仅创建新导读项。

### 3.6 Completion 的两个维度

- **Functional Completion：** 实现与独立验证符合 Approved Design；
- **Comprehension Delivery：** 所有 Human-selected Walkthrough Blocks 和 Policy 新增的重要导读项均有可信的解释、真实源码引用和相应验证说明。

两者分别判断。**Walkthrough 缺失不应被伪装成业务实现失败；也不能把缺失导读称为已经完成的理解交付。** MVP 不增加新的复杂 Workflow Phase / 人工审批 Gate。具体报告方式、已完成 Slice 的补充导读处理方式仍由后续 Design 明确。

---

## 4. 目标用户体验：从 Design Review 到最终导读

### 4.1 本地 Browser Review（MVP）

Design Draft 仍由 Coding Agent 产生并保存在 Artifact Controller 中。现有 Ruby Review Server 在 loopback 地址一次性提供交互式 Human Design Review，展示设计、Logical Blocks、Rationales、Policy 推荐与准确的 Design Identity。

页面中：

- 设计内容可读，Pseudocode 不因 UI 而丢失原有控制流；
- Logical Blocks 和 Design Rationales 各自支持 Walkthrough / Summary / None（内部 Agent Managed）；
- Policy 预填默认值，人类通过 Dropdown、Checkbox 等简单控件改变；
- 不在每一行 Pseudocode 上放一个控件；
- 可以在同一页面提交 Clarification，并在问题中引用相关 Block；
- Design Rationale 与相关 Block 可互相定位；
- Approve / Reject / Clarification 继续采用现有语义；
- 由 Controller 验证 Design Identity 和提交内容；Approval 同时保存有效 Focus。Clarification 和 Reject 不保存本次 Focus。

Completion Review 也通过一次性 Ruby Review Server 展示 Code-Aligned Walkthrough 并接收理解反馈。两种审查都使用普通浏览器。离线 HTML 可以用于只读审查；离线 Focus/Approval JSON 往返不属于首次发布验收。现有文本/CLI 路径保留。

### 4.2 Clarification

MVP 使用 Browser Review 中的一个自由文本问题，用户可在同一条请求中列出多个问题或引用相关 Block。Coding Agent 回答后，设计仍待审批，用户再次审查并决定。结构化的逐 Block 批量输入可后续评估。

**Clarification 与 Approve 是独立决定。** 回答问题后仍需用户明确批准。连续的实时浏览器问答不在 MVP 范围。

### 4.3 最终 Walkthrough 的期望样貌

每个需要深入理解的 Block 可呈现：

```text
BLOCK-003 — 核心业务行为

┌────────────────────────────┬──────────────────────────────┐
│ Approved Pseudocode        │ Actual Implementation        │
│ 计算剩余可退款金额         │ remaining = paid - refunded  │
│ 超额时拒绝退款             │ raise RefundError if ...     │
└────────────────────────────┴──────────────────────────────┘

How：代码具体做什么；Ruby 方法/语法在这里怎样工作
Why：关联的 RATIONALE-002、RATIONALE-004 在实现中如何体现
Example：已付 100、已退款 30、请求 80 → 拒绝
Verified by：该行为对应的测试或其他验证，及不足之处
Source：真实文件／方法／代码范围
```

**不是 Git Diff 的逐行对应。** 一条设计步骤可对应多行/多个方法；一段代码也可服务多个设计步骤。目标是行为等价、容易理解，而不是逼 Agent 把代码写成 Pseudocode 的形状。

实现展示优先围绕关键逻辑；普通 Logging、Boilerplate、RuboCop 调整不需要挤满导读。可先给简短 Implementation Map，再逐个关键 Block 阅读，必要时可追问。长期可再升级交互式 Walkthrough。

### 4.4 Slugifier 的实际例子

已批准的设计意图：带重音的拉丁字母先按 Unicode NFD 分解，再去掉组合重音，保留 ASCII 基础字母。

真实 Ruby 代码示意：

```ruby
ascii = input.unicode_normalize(:nfd).gsub(/[^A-Za-z0-9\s-]/, '')
slug = ascii.downcase.gsub(/[\s-]+/, '-')
```

导读应解释 `unicode_normalize(:nfd)` 的含义，如何把 `é` 分为基础 `e` 与组合重音，以及后续过滤如何保留 `e`；与曾被拒绝的 `Café 42 → caf-42` 相比，最终得到 `Café 42 → cafe-42`。对于初学者应进一步解释 Ruby `:nfd` 的具体语法，不能只重复抽象设计理由。

这是“Design 阶段理解 Why 与行为，Implementation 后理解实际代码 How”的典型例子。

---

## 5. Human Comprehension Policy — 功能与初步分类

### 5.1 Policy 的职责

Policy 不是“允许 Agent 写哪些代码”的白名单，也不是替代 Contract 的正确性规则。它用于：

1. 在 Design 阶段**预填**各 Logical Block 的推荐 Level；
2. 在 Implementation 阶段根据**真实实现**重新检查类别、触发自动升级，并保留需要导读的解释；
3. 在 Verification 阶段帮助判断哪些 Design-to-Code Mapping / Test Coverage 必须被核对；
4. 在 Completion 阶段决定怎样呈现每一项人类理解内容。

### 5.2 分类是语义分类，不是关键词匹配

一个 Ruby `validate` 可能只是方法参数类型检查，也可能是 Rails Model Validation，还可能是退款权限业务规则。不能只按名称决定。

```ruby
raise ArgumentError unless amount.is_a?(Numeric)        # 常规输入保护，通常 Agent Managed
validates :email, presence: true, uniqueness: true        # Rails 数据有效性规则，通常 Summary
validate :refund_does_not_exceed_paid_amount             # 重要业务规则，通常 Walkthrough
```

一个实现可以有多个 Category，取需要关注的最高等级；**具体影响优先于表面语法**。Examples 是给 Agent 的上下文指导和项目级纠偏，不是强制 AST 字符串规则。项目应允许增加语言/框架示例或调整某个 Example 的 Category / Level，不需要新增每种 Framework 的 Category。

### 5.3 初步 Category 表（**建议，非最终批准 Schema**）

| Category | 默认 Level | 典型例子／调整依据 |
|---|---|---|
| `business_logic` | walkthrough | 定价、退款金额、订阅规则、关键过滤条件 |
| `domain_state_transition` | walkthrough | Active → Suspended → Cancelled |
| `data_transformation` | walkthrough | 重要订单／金额／日期映射；简单字段重命名可 summary |
| `public_interface` | summary | API 输入输出；隐藏关键业务规则时提升 |
| `schema_change` | summary | `add_column`；改变关键兼容性或约束时提升 |
| `schema_constraints` | summary | Rails Model Validation、DB 约束；重要业务约束提升 |
| `data_migration` | walkthrough | Backfill、批量重算、可能破坏历史数据的变更 |
| `data_access` | agent_managed | 普通查询；影响业务收费范围/权限/完整性则提升 |
| `security_authorization` | walkthrough | 权限检查、身份边界、认证敏感流程 |
| `concurrency_reliability` | walkthrough | 事务、锁、幂等、并发冲突；说明具体失败场景 |
| `error_recovery` | summary | 普通错误处理；重要补偿/重试一致性则提升 |
| `architecture_boundary` | walkthrough | 重要职责、组件协作与边界；纯整理可降级 |
| `external_integration` | summary | 已批准 Gem/API 使用；关键认证/协议/映射提升 |
| `complex_implementation` | walkthrough | Ruby `define_method`、`method_missing`、反射、重要复杂算法/设计模式；需解释语言机制 |
| `runtime_deployment` | summary | 配置、运行环境、部署；生产行为/安全变化提升 |
| `defensive_programming` | agent_managed | 常规 Method 入参检查、普通保护代码 |
| `internal_refactoring` | agent_managed | 普通 Private Helper 抽取、Lint 修复 |
| `observability_testing` | agent_managed | 常规 Logging、测试工具代码；重要审计规则/覆盖缺口提升 |

**注意：** “复杂”不能只凭 Agent 主观感觉。尽可能通过具体技术机制及其实际影响识别。普通 Enumerable Chain、普通 Service Object 不自动等于 Complex。

### 5.4 Phase Actions：通用 Profile + 少量 Category Override

| Level | Design | Implementation | Verification | Completion |
|---|---|---|---|---|
| Walkthrough | 解释关键设计与例子 | 记录 Design-to-Code Mapping、技术选择、关联 Rationale、实际源码 | 核对源码/行为映射及测试覆盖 | 左右对照、How/Why、例子、验证状态 |
| Summary | 解释主要行为 | 记录实现方式与影响 | 按原有 Contract 验证；核对重要描述 | 简短行为说明 |
| Agent Managed | 不额外展开普通细节 | Agent 自行实现 | **依旧照常验证** | 默认不展示，异常才出现 |

对于 `complex_implementation` 等特殊类别，可以覆盖：Design 说明为什么不用简单方案；Completion 解释 Ruby/语言语法与真实运行过程。**无需为每个类别重复写四套规则。**

### 5.5 Escalation 与优先级

自动提升建议触发条件包括：

- 新的业务结果或关键领域规则；
- 权限、安全或身份边界变化；
- 数据含义/完整性、破坏性数据操作变化；
- 重要事务、锁、重试与并发行为；
- 与原先 Mental Model 不同的关键架构选择；
- 新引入 Metaprogramming、反射、复杂算法等非直观机制；
- 重要缺失测试、验证不足或尚未解决的限制。

优先规则：

1. 人类 Design 阶段对 Block 的明确选择覆盖 Policy **默认建议**；
2. Project Examples 用于改变分类指导与默认推荐；
3. 未覆盖部分使用通用 Category Defaults；
4. **Implementation 出现新的重要事实时，Policy 自动提升并 Surface，不能因为人类先前选了 Agent Managed 就压掉新发现；**
5. 无论 Level，发现 Contract Contradiction 走 Design Defect，发现测试失败/Verification Gap 走现有验证流程。

### 5.6 Policy 文件与 Snapshot

建议维护可修改的 Project Policy（例如 `.comprehension-workflow/comprehension-policy.yml`）和每 Slice 的**有效 Policy Snapshot**。Snapshot 要保留实际规则内容，而不只是 Hash，使历史导读可复现。该 Snapshot 何时固定（初建 Slice / Approval 前）与批准后的更改行为需要在具体设计中明确；当前倾向 Design 使用同一规则、Approval 后 Implementation 使用稳定规则。

#### Illustrative YAML（概念草图，不是最终 Schema）

```yaml
version: 1
profiles:
  walkthrough:
    design: [explain_choice, show_example]
    implementation: [capture_code_mapping, capture_rationale]
    verification: [check_mapping, reconcile_behavior_tests]
    completion: [show_pseudocode_and_code, explain_syntax, show_example]
  summary:
    implementation: [capture_approach]
    completion: [summarize_behavior]
  agent_managed:
    verification: [verify_contract]

categories:
  business_logic: {level: walkthrough}
  security_authorization: {level: walkthrough}
  data_migration: {level: walkthrough}
  schema_change: {level: summary}
  schema_constraints: {level: summary}
  defensive_programming: {level: agent_managed}
  complex_implementation:
    level: walkthrough
    phase_overrides:
      completion: [explain_language_mechanism]

examples:
  - feature: Ruby method argument type check
    category: defensive_programming
    reason: Routine parameter validation
  - feature: Rails model validates
    category: schema_constraints
    reason: Affects which records can be saved
  - feature: Rails migration add_column
    category: schema_change
  - feature: Rails data backfill
    category: data_migration
  - feature: Ruby define_method / method_missing
    category: complex_implementation

escalation:
  walkthrough_when:
    - changes_business_outcomes
    - changes_authorization_behavior
    - changes_data_meaning_or_integrity
    - introduces_important_concurrency
    - introduces_nontrivial_implementation_mechanism
```

---

## 6. 概念工作包与候选小型 Implementation Slices

**说明：以下六项是 Conceptual Workstreams / 能力组，不是六个已经由人类选定大小的 Implementation Slices。** 真正的 Slice 由人类按自己的理解能力从中挑选和拆分。候选小块只是示例，Codex 不应自动创建全部 Slice。

### Workstream A — Logical Block Identity & Rationale Mapping

**目标：** 把 Approved Design 的 Pseudocode 组织成适合人类关注的逻辑块，并关联 Design Rationale。

**应交付的能力：**
- Logical Block ID、组件/Namespace Ownership、对应的 Pseudocode 范围和标题；
- 多个 Rationale ID 与 Block 的关联；
- Design Version / Hash 关联，避免错配；
- 大方法内按职责拆分、普通检查合并，跨组件用多个 Block 串起逻辑；
- Design 改版时如何防止语义不同却错误沿用旧 Focus。

**候选小 Slice（仅供人类挑选）：**
- A1：在 Design Draft 中明确呈现可识别的 Logical Blocks 和 Rationale IDs；
- A2：保存和验证 Block/Rationale 的结构、引用与设计身份；
- A3：处理 Design Revision 后的 Focus 关联与失效规则（如需要可后置）。

**可验证成果：** 一个包含 50 行单 Method Pseudocode 的设计，能被合理划分为多个独立 Block；每个 Block 只属于一个设计组件；可关联零至多条 Rationale；每个 ID 都能定位到确切设计内容；不强制每行一个 Block。

**设计仍可讨论：** ID 的具体格式、是采用文档内锚点还是分离的索引记录、改版后重用 ID 的判断办法。

### Workstream B — Comprehension Policy

**目标：** 用通用 Defaults + Framework/Lang Examples + Project Overrides 形成 Design 推荐与 Implementation 自动升级的准则。

**应交付的能力：**
- 三个理解 Level，语义 Categories，常见语言/框架例子；
- 各 Phase Action Profile；
- 项目覆盖/自定义 Example 和 Category 的可用机制；
- Human 选择覆盖默认值；
- Implementation 发现新重要决定时自动升级，并说明为什么；
- 有效 Policy 与具体 Slice 关联/保存。

**候选小 Slice：**
- B1：Policy 默认语义、可读配置与加载；
- B2：Framework Examples 与 Project Override；
- B3：基于 Policy 对 Design Blocks 产生初始推荐；
- B4：Implementation 时识别新增重要技术决定并 Escalate；
- B5：Policy Snapshot / 历史版本一致性。

**可验证成果：** 同样是 Validation，普通方法类型检查建议 Agent Managed，Rails Model Validation 建议 Summary，退款权限规则建议 Walkthrough；修改项目 Example 能改变推荐；Human 选择不被普通默认规则覆盖；Implementation 新增关键锁/权限行为自动 Surfacing。

**设计仍可讨论：** LLM 分类的可审计理由、歧义时如何处理、Rule vs Prompt 的最小平衡、何时冻结 Snapshot。

### Workstream C — Browser Design Review & Focus Selection

**目标：** 不依赖 Coding Agent 原生交互能力，在本地浏览器完成 Focus Selection 和现有 Design Review。

**应交付的能力：**
- 一次性 Ruby loopback Browser Review；保留可离线打开的只读 HTML；
- Design Rationale 与 Pseudocode Logical Blocks 清晰展示；
- Policy 默认推荐，控件允许 Human 独立改变 Logical Block 和 Design Rationale 的 Level；
- 在浏览器提交 Clarification、Approve 或 Reject，保留现有语义；
- Controller 校验 Design Version、内容 Hash、Policy、Focus Basis、Target IDs 和决定，再保存有效的决定；
- 保留文字模式；浏览器体验无需 Agent Adapter。

**候选小 Slice：**
- C1：可离线阅读的 Review HTML（只展示，不修改 Workflow）；
- C2：Policy 预选 + Human Focus 控件及本地状态；
- C3：使用现有 Focus Exchange 校验和持久化 Focus，将浏览器提交与 Controller 的决定路径连接；
- C4：将浏览器 Clarification 与已有 Approval Gate 集成；
- C5：处理设计修订、重复提交、旧版本提交等边界。

**可验证成果：** 开发者在浏览器调整 Block 和 Rationale Focus，提交 Clarification 后仍可回到审查；批准后，Controller 保存与准确 Design Identity 关联的 Focus，拒绝不匹配的设计 Hash。

**可后续评估：** 结构化的逐 Block Clarification、用户界面是否提示未选中的重要内容。

### Workstream D — Implementation Comprehension Capture

**目标：** Agent 在编码过程中逐步保存人类关心的真实实现对应关系，而非 Completion 时靠聊天记忆重新猜测。

**应交付的能力：**
- Human-selected Walkthrough Block → 真实 Class / Method / 文件 / 代码范围；
- 与相关 Pseudocode、Rationale、实现决定、可观察例子的连接；
- Summary Level 的简要行为/实现方式说明；
- Agent Managed 不产生冗长导读；
- 实现中新出现的重要技术选择标注独立 Implementation Focus ID、关联 Design Block、说明新事实及 Policy 升级原因；
- 记录必须基于实际代码，允许一个 Block 对多个 Source Ranges 或几个 Blocks 共享代码；
- 不强制每写一行就追加 Artifact，可按完成的行为块在 `in_progress` Attempt 中增量更新。

**候选小 Slice：**
- D1：实现中的 Block-to-Source Mapping 记录结构；
- D2：编码过程中逐步记录，修改后的代码位置重新核对；
- D3：新增 Implementation Focus Item 与 Policy 自动升级；
- D4：重要 Rationale/例子/技术说明的整理和一致性检查。

**可验证成果：** Slugifier 已标记 NFD Block 能映射到真实 `unicode_normalize(:nfd)`；实施中新增的非平凡行锁也会出现解释；如果设计步骤被多个 Method 协作完成，可表示该关系而不虚构逐行对应。

**设计仍可讨论：** 具体记录格式、何时保存增量记录、源码后续修改导致引用陈旧时的处理、如何避免虚构解释。

### Workstream E — Comprehension Verification & Test Reconciliation

**目标：** Independent Verifier 不仅验证功能，还核对人类将阅读的关键解释是否真实。

**应交付的能力：**
- 核对 Walkthrough 关注项与具体源码存在、对应行为一致；
- 检查重点 Rationale 是否在真实代码中体现；
- 对重要行为报告：直接测试、其他方式验证、证据不足、未验证；
- 区分测试文件/测试数量与真正覆盖的 Behavioral Intent；
- 不降低原来所有 Requirements 必须验证的规则；
- 对无法验证的 Code Mapping 明确记录缺口，不允许凭空编造。

**候选小 Slice：**
- E1：映射存在性和源码位置检查；
- E2：对照 Approved Pseudocode 的行为一致性审查；
- E3：按 Block 整理 Test / Check 与未覆盖项；
- E4：对导读事实不完整的明确报告，避免误称全部满足。

**可验证成果：** `Café 42 → cafe-42` 有清楚的测试关联；只做了代码审查的行为不会被标成有直接测试；虚构 Method 或过时代码位置被识别；常规 Defensive Checks 仍按既有 Verification 执行。

**设计仍可讨论：** 如何用最少的新元数据表达证据、Verifier 如何避免与 Implementation Agent 共用未经核对的解释。

### Workstream F — Post-Implementation Design-to-Code Walkthrough

**目标：** 将已经验证的 Mapping 整合为真正帮助人类理解源码的交付，取代原先只报告执行数量的 Summary。

**应交付的能力：**
- 以 Approved Pseudocode / Logical Blocks 组织内容；
- 简要 Implementation Map（必要时）→ 左右 Design-to-Code 对照 → How/Why → 实例 → 验证覆盖；
- Design Rationale 就地解释，关联 0/1/多条理由；
- 包括 Policy 新增的 Implementation Focus Items；
- 不同 Level 使用不同展示密度；
- 真实文件/方法链接、相关原始 Artifacts 可追溯，但不是正文主体；
- 报告 Functional Completion 与 Comprehension Delivery 的独立结果；缺少导读不应伪装为代码失败，也不能宣称理解交付完整。

**候选小 Slice：**
- F1：渲染 Block Walkthrough 并在本地 Completion Review 中展示；
- F2：插入 Rationale、源码、示例与测试覆盖说明；
- F3：组合 Implementation 新发现与 Summary/Agent Managed 内容；
- F4：与 Completion 连接，报告导读完整性及失败/缺失情况；
- F5：基于 Slugifier 的阅读体验验收与更复杂多组件案例。

**可验证成果：** 开发者不看全部源码也能回答“当初批准的行为在何处实现、用了哪些关键语言特性、为什么这样写、什么被测试、什么没有直接测试”。普通日志与重复 Test Counts 不占据正文。

**设计仍可讨论：** Final Walkthrough 使用 Markdown 还是静态 HTML；导读丢失后的重建能力；旧完成 Slice 的向后兼容性；Completion 封存与派生文件重建怎样共存。

---

## 7. 工作包之间的依赖与推荐开发路径

```text
现有 Core Loop（已可运行）
        |
        v
A. Logical Blocks & Rationale IDs
        |                       \
        v                        \
B. Policy Defaults/Examples      \
        |                         v
        +---------------------> C. Browser Human Review UI
                                  |
                                  v
                        Human-selected Focus + Approval
                                  |
                                  v
D. Implementation Capture <---- B 的 Implementation Escalation
        |
        v
E. Mapping & Test Verification
        |
        v
F. Design-to-Code Walkthrough + Comprehension Delivery
```

建议人类优先挑选**最小可单独验证的 Slice**，例如先做 A1，再在现有 Review 体验中检查 Block 划分是否好懂；之后根据实际学习效果决定下一片。**不要让 Codex 自动一次创建全部工作包**。必要时 Workstream 可以再细拆，也允许开发者有意合并相邻小 Slice。

### Dogfooding 与测试数据

真实 Dogfooding 可使用现有的 Browser Design Review、Policy、增量 Capture 和 Completion Review。自动测试应在临时项目中重建所需状态，保留本地自托管历史供人工回顾。

---

## 8. Release Candidate 的验收标准

### Core Feature Development Complete

- A–C 已实现版本绑定的 Logical Blocks 与 Rationales、Policy 推荐与冻结、Browser Design Review 和 Focus 选择。相关格式见 [Focus Target Contract](focus-target-contract.md)。
- D 已实现增量 Capture、源码变更后的重新核对，以及兼容发现的 `IMPL-*` 登记和导读集成。改变 Approved Design 契约的发现继续走 Design Defect。
- E–F 已实现绑定最终候选的 Independent Verification、按 Target 的覆盖状态和代码对齐的 Completion Review。Functional Conformance、Comprehension Delivery 和 Coverage 分别报告。

### Release Validation Pending

在干净 checkout 中通过完整测试和打包验证后，使用安装后的当前版本在新项目中完成一次人工 Dogfooding。版本见 [VERSION](../VERSION)，变更见 [Changelog](../CHANGELOG.md)。以下是发布验收标准。

1. **完整 Core Loop**：人类自行选定任意合理大小的 Implementation Slice；Design、Approval、Requirements、Tests、Implementation、Verification、Completion 仍可正常运行。
2. **人类控制理解范围**：Browser Design Review 提供 Policy 推荐，可独立调整 Logical Blocks 和 Design Rationales 的 Walkthrough / Summary / None，批准时随准确 Design Identity 保存。
3. **Framework-Agnostic Policy**：有通用默认规则与自定义 Example；Rails/Ruby 的实例证明分类有差异；不需为 Go 等未来语言重写核心引擎。
4. **Implementation 新发现不会沉默**：Agent 根据 Policy 登记重要且符合契约的技术决定，经核对后进入导读；违背 Approved Design 的变更走原设计缺陷路径。
5. **可信 Design-to-Code Mapping**：关注的 Block 能找到真实代码；Verifier 可以识别不准确的引用和不一致的解释。
6. **理解导向的交付**：Walkthrough 包含 Pseudocode、真实代码、How、相关 Why、实际行为案例和对应测试；没有陷入 Execution Report 的数字与链接堆砌。
7. **如实显示缺口**：能区分功能完成但导读不足的情况，不虚报人类已经理解。
8. **Agent-agnostic Browser Review**：现有一次性 Ruby loopback Server 支持 Design Review 的 Approve / Clarify / Reject 与 Completion Review 的 Code-Aligned Walkthrough 和理解反馈。无需专用 Adapter、常驻服务或离线 Focus/Approval JSON 往返。
9. **实际 Dogfooding**：以 Slugifier 的已知行为作回归验证，再用安装后的版本完成一个涉及多个组件或重要实现决定的真实 Slice，验证增量 Capture、恢复、修改后的重新核对、Independent Verification 和 Completion。
10. **可发布的范围控制**：Release 不依赖自动 Feature/Conceptual Planning、多 Agent Adapter 或实时网页问答。
11. **发布可复现**：仅用 Git 跟踪的文件即可运行完整 RSpec、RuboCop 与打包安装测试。Browser smoke test 在临时项目中建立所需记录，真实历史保留在本地且不参与自动测试。

### 安装与验证顺序

1. 使用干净 checkout 和 Ruby 3.3，运行 `bundle install`、`bundle exec rspec` 和 `bundle exec rubocop`，再运行 `ruby bin/comprehension-artifacts --version` 确认包版本。
2. 先用 `ruby bin/release --agent-home "$(mktemp -d)"` 安装到临时 Agent Home。用输出中 `cli` 的绝对路径运行 `--version`，再对 checkout 之外的空项目运行 `--project /path/to/new-project --slice smoke status`。预期版本与 `VERSION` 一致，状态为 `design / initialize`。
3. 确认临时安装后，用同一份 checkout 运行 `ruby bin/release` 更新 `~/.agents/skills/comprehension-workflow`。保留安装器返回的备份。核对 `RELEASE.json` 和安装后 CLI 版本。在新 Agent 会话中，从安装后的 `SKILL.md` 和 CLI 开始。需要语法高亮时，CLI 所用 Ruby 应能加载 Gemfile 中的 Rouge。
4. 选择一个涉及多个组件的真实 Slice，使用安装的运行时完成两次 Browser Review。核对设计决定与 Focus 持久化，暂停后恢复，修改已映射源码，登记一个兼容的 `IMPL-*`，并检查 Independent Verification 与 Completion 分别呈现功能结论、导读状态和每个 Target 的覆盖依据。验证提交后的一次性服务退出，也确认审查页在等待提交期间可打开。

---

## 9. 仍需在各自 Design Review 决定的事项

这些**不是要求在启动所有开发前全部再讨论一遍**，而是在对应能力的 Design Draft 中提出清楚、可判断的方案。

- **Block Identity：** 精确格式、文档嵌入方式、版本变更与失效规则；
- **Policy：** 最小有效 YAML Schema、项目 Override 优先级细节、Snapshot 的确定时点；
- **Browser Review：** 逐 Block 的结构化 Clarification 是否值得后续支持；
- **Capture：** 增量记录放在哪个 Artifact、代码改动后怎样刷新 Mapping、来源与身份保证；
- **Verification：** 实际源码如何核对、测试覆盖怎样区分不同证据强度；
- **Walkthrough：** Markdown/HTML 最终呈现媒介、导读缺失或损坏时如何恢复、旧 Slice 的兼容方案；
- **边界：** Comprehension Delivery 的记录状态可以独立呈现，但不要轻率修改现有 Functional Completion 不变量。

**允许 Codex 挑战本文件中的提议。** 若发现某项设计不合理，应清楚解释替代方案的行为差异、用户体验影响及例子，交由人类在对应 Slice 的 Design Review 阶段决定。

---

## 10. 长期 Roadmap（明确不进入当前 Release 的依赖）

- 离线 Focus / Approval 的 JSON 交互替代流程；
- 通过 Git 分享 Workflow Artifacts 与团队协作；
- 浏览器中即时与 Agent 进行 Clarification / 连续对话；
- Codex、Claude Code 等可替换的 Agent Adapters；
- 交互式 Post-Implementation Walkthrough、按代码位置深入追问；
- 跨模型/跨供应商的 Independent Verification；
- Source Identity Git Commit 与 File Manifest/Snapshot 的开发者友好选择改进；
- Design Version 从 `v1.0` 风格简化为 `v1` 等（需要兼容历史）；
- Verification Gap 的独立补证据路径、旧记录恢复和派生报告重建体验；
- 对不同项目规模、不同开发者经验的 Comprehension Granularity 继续真实验证。

自动 Feature Planning / Conceptual Slice Planning **不是当前所需的后续必做项**。未来如有真实需求再单独评估。

---

## 11. 建议交给 Codex 的启动说明

> 请阅读本规划文档，作为 Comprehension Workflow 后续开发的产品方向和设计上下文。不要把其中六个 Workstreams 当作必须一次性开发的六个 Implementation Slices。它们只是概念工作包；实际 Slice 由我来选择范围与大小。
>
> 我们的 Release 目标只包含一个 Human Comprehension First 的 Implementation Slice Loop，不包含自动 Feature Planning、Conceptual Slice Planning 或多 Agent 编排。
>
> 在安装后的新项目中，对人类明确选择的 Slice 使用 Comprehension Workflow。先提交 Design Draft 与具体可观察的例子，等 Human Approval 后再进入 Implementation。以实际记录检验发布验收标准。
>
> 目前旧的 `implementation-slice-summary` v1.0 不应继续按 Execution Report 的方向开发。未来应围绕 Policy + Human Focus + Verified Design-to-Code Mapping 实现 Post-Implementation Walkthrough。

---

## 12. 最后提醒：用什么衡量成功

**失败的交付：** “我实现了 10 条要求，26 个测试通过，生成了这些 Artifact，相关 Evidence 链接在这里。” 这可能很可靠，却不一定帮助人理解任何重要代码。

**我们追求的交付：** “你当初批准了这个行为，这是最终实现它的 Ruby 方法；代码如何执行、为什么采用这个技术选择、有哪些你在 Design 阶段没预见的决定、什么行为被直接测试、什么仅经其他方式验证，都在对应的 Logical Block 里讲清楚。”

最终目标不是让人类完整重演 Agent 的编码过程，而是让人类**掌握重要实现的 Mental Model，并清楚知道哪些普通细节已委托给 Agent**。
