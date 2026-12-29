# 02: 追溯图校验可执行报错指引

## 目标与范围

增强构建收尾阶段追溯图校验器（`validate_build_trace`）的错误诊断信息。当追溯图出现边方向写反、关系选错、端点类型不匹配、覆盖缺口、悬空引用、锚点非法或需求基线篡改时，校验报错直接指出问题节点与可执行修复动作，让代理无需翻阅校验源码即可一次修好。合法追溯图的校验判定、输出结构与通过结果完全保持不变。

<details>
<summary>Extracted Requirements (R1..Rn)</summary>

- **R1**: 追溯图存在边方向错误、拓扑违例或缺失关联时，校验报错必须明确指出具体问题节点/边以及可直接执行的修复方式（来源：US-4 / slice.md）。
- **R2**: 合法的追溯图校验行为、返回结构、Markdown 渲染输出与退出码必须保持不变（来源：slice.md）。

</details>

<details>
<summary>Agent Guardrails: Out of Scope / Non-Goals (Not Required for Human Review)</summary>

- 不修改 `BuildTraceAuditFailure`（`{ ok: false, errors: string[] }`）与 `BuildTraceAuditSuccess` 的顶层 JSON 字段结构。
- 不修改 `validate_design_trace.mts`（设计期校验已有明确规则提示，本切片仅覆盖构建期 `validate_build_trace`）。
- 不将 `unownedCode`（未关联设计的代码）升级为硬报错，也不调整 `cw080-01` 的语义分诊逻辑。
- 不新增 CLI 参数、配置开关或环境变量。

</details>

## 用法

CLI 与模块调用签名保持不变，仅在失败时输出带 `Fix:` 可执行指引的错误条目：

```sh
# Happy path（合法追溯图，行为与输出完全不变，exit 0）
node skills/cw-build/scripts/validate_build_trace.mjs \
  .cw/slices/my-slice/trace.build.tmp.json \
  --design-trace .cw/slices/my-slice/trace.json --markdown
```

```json
// Failure path（存在边方向写反、关系选错或覆盖缺口，exit 1）
{
  "ok": false,
  "errors": [
    "edges[4] (AT1 --verified_by--> R1) violates topology for test (acceptance) -> requirement (business). Allowed for \"verified_by\": requirement -> test (acceptance), design (edge_case) -> test, design (rule) -> test (unit | pbt). Fix: reverse edge direction to { \"from\": \"R1\", \"to\": \"AT1\", \"relation\": \"verified_by\" }.",
    "edges[5] (C1 --verified_by--> UT1) violates topology for code (symbol) -> test (unit). Allowed for \"verified_by\": requirement -> test (acceptance), design (edge_case) -> test, design (rule) -> test (unit | pbt). Fix: change relation to \"exercised_by\" ({ \"from\": \"C1\", \"to\": \"UT1\", \"relation\": \"exercised_by\" }).",
    "Acceptance coverage gap: Requirement \"R1\" has no direct or indirect path to any acceptance test. Fix: add { \"from\": \"R1\", \"to\": \"<AT_ID>\", \"relation\": \"verified_by\" } (or link an edge_case via bounded_by -> verified_by). Available acceptance tests: AT1, AT2.",
    "Edge case coverage gap: Design edge_case \"EC1\" has no verified_by edge to any test. Fix: add a direct edge { \"from\": \"EC1\", \"to\": \"<TEST_ID>\", \"relation\": \"verified_by\" } (indirect coverage via code does not count). Available tests: AT1, AT2, UT1."
  ]
}
```

## 核心业务逻辑

> 注意：下方为核心不可违背规则与产品边界情况——如有异议请在此直接提出。

### 核心规则

| 编号 | 规则 | 核心要求 |
| --- | --- | --- |
| `[D1]` | 拓扑错误三阶自动诊断 | 边拓扑违例时，校验器必须按顺序诊断：① 反转端点后是否合法（提示直接交换 `from`/`to`）；② 同向更换关系是否合法（提示改用具体关系名）；③ 反转且换关系是否合法（提示同时交换并改关系）；若均不合法，则列出该关系允许的完整拓扑规则并给出针对常见端点误用的具体修复方式。 |
| `[D2]` | 覆盖缺口给出可直接写入的边模板 | 需求缺少验收测试或边界缺少直接测试时，报错必须明确指出缺失节点 ID、可直接添加的 JSON 边格式，以及当前图中可用的候选测试节点 ID（若无候选测试节点则明确提示先新增对应 `kind` 的 `test` 节点）。 |
| `[D3]` | 悬空引用、锚点与基线违例均附修复动作 | 未知关系、悬空 `from`/`to`、非法 `anchor` 格式及 `--design-trace` 需求篡改报错，都必须附带具体的修复指引（如合法关系清单与推荐值、锚点格式示例；删除/修改基线需求须恢复基线，构建期新增需求须移除或改记 `origin: "build-delta"`）。 |
| `[D4]` | 合法图与既有契约零回归 | 所有合法追溯图的判定结果、`stats`、`audit`、`--markdown` 输出与退出码保持完全一致；失败输出仍维持 `{ ok: false, errors: string[] }` 且保留原有定位关键词（如 `violates topology`、`dangling`、`Acceptance coverage gap`、`Edge case coverage gap`）。 |

### 业务边界情况

| 场景 / 条件 | 预期行为 |
| --- | --- |
| `[EC1]` 边方向写反且关系同时写错（如 `EC1 --realized_by--> R1` 或 `UT1 --verified_by--> C1`） | 诊断到反转端点并替换关系后合法，直接给出一步到位的边修复建议（如 `{ "from": "R1", "to": "EC1", "relation": "bounded_by" }`），避免代理先改方向再撞关系错误。 |
| `[EC2]` 覆盖缺口报错时图中存在大量候选测试节点（超过 5 个） | 候选测试 ID 列表最多展示前 5 个（按出现顺序）并追加 `... (+N more)`，避免单条报错过长刷屏。 |
| `[EC3]` 某节点因自身 schema 错误被跳过，随后有边引用该节点 ID | 边校验仍报告悬空引用，同时在修复指引中提醒检查该节点是否已定义或因上方节点错误被跳过。 |
| `[EC4]` 追溯图存在 `unownedCode`（未关联设计的代码）但无硬错误 | 继续返回 `ok: true` 并在 `audit.unownedCode` 中如实报告，不升级为硬错误，保持与语义分诊流程兼容。 |

<details>
<summary>Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist (Not Required for Human Review)</summary>

- [ ] 覆盖全部 6 种关系的反转边诊断：`realized_by`、`bounded_by`、`constrained_by`、`implemented_by`、`verified_by`、`exercised_by`。
- [ ] 覆盖同向错关系诊断：`R1 --realized_by--> EC1`（推荐 `bounded_by`）、`R1 --realized_by--> T1`（推荐 `constrained_by`）、`C1 --verified_by--> UT1`（推荐 `exercised_by`）、`D1(rule) --exercised_by--> UT1`（推荐 `verified_by`）。
- [ ] 覆盖反转+错关系组合诊断：`EC1 --realized_by--> R1`（推荐反转并改 `bounded_by`）、`UT1 --verified_by--> C1`（推荐反转并改 `exercised_by`）。
- [ ] 覆盖端点类型/子类不兼容的针对性提示：`R1 --verified_by--> UT1`（提示 `acceptance` 要求）、`D1(rule) --verified_by--> AT1`（提示仅允许 `unit`/`pbt`）、`T1(tradeoff) --implemented_by--> C1`（提示 `tradeoff` 不可指向代码/测试）。
- [ ] 覆盖未知关系名时：若两端节点存在且有合法关系，直接推荐该关系；否则列出全部 6 种合法关系。
- [ ] 覆盖覆盖缺口中「有候选测试」「无候选测试」「超过 5 个候选测试截断」三种情况。
- [ ] 覆盖非法 `anchor` 回显原值并给示例、悬空引用附带检查提示、以及 `--design-trace` 需求删除/修改/新增的修复指引。
- [ ] 验证既有全部 `validate_build_trace.test.mts` 断言零破坏，且执行 `npm run check`（含 `build:cw-build`、typecheck、lint、全部测试）全绿。

</details>

## 前提与关键取舍

> 注意：请先核对下方默认假设与不可逆取舍——如有异议，请在阅读架构前直接叫停。

### 假设

| 假设（默认采用） | 备选方案 | 若判断错误的影响 |
| --- | --- | --- |
| `[T1]` 修复指引直接嵌入现有 `errors: string[]` 每条消息尾部（以 `Fix: ...` 呈现），不新增结构化 `hints` 字段。 | 新增顶层 `diagnostics: { message, fix }[]` 字段与 `errors` 并存。 | 若下游外循环需要程序化拆解建议动作而非交给 LLM 阅读，后续需再扩展返回结构；但当前消费方均为代理与人类，纯字符串最简洁且零破坏。 |

### 不可逆取舍

无 — 本切片仅增强错误文案，不涉及持久化 Schema、外部契约变更或新增运行时依赖，所有改动均完全可逆。

## 架构与数据

本切片不新增公开类型、类或函数，仅增强 `src/cw-build/validate_build_trace.mts` 内部错误格式化逻辑，公开入口签名保持不变：

```text
validateBuildTrace(input: unknown, options?: ValidateBuildTraceOptions): BuildTraceAuditResult
  Responsibility: 校验构建期追溯图 schema、拓扑、需求基线不可变性与覆盖审计，并在失败时输出带可执行修复指引的 errors 列表。
  Input: 完整构建期追溯图 JSON 与可选设计期基线 — e.g., { schemaVersion: 1, slice: "cw080-02", nodes: [...], edges: [{ from: "AT1", to: "R1", relation: "verified_by" }] }
  Output: BuildTraceAuditSuccess（与现状完全一致）或 BuildTraceAuditFailure — e.g., { ok: false, errors: ["edges[0] (AT1 --verified_by--> R1) violates topology ... Fix: reverse edge direction to { \"from\": \"R1\", \"to\": \"AT1\", \"relation\": \"verified_by\" }."] }

renderBuildTraceMarkdown(result: BuildTraceAuditSuccess): string
  Responsibility: 将通过校验的审计结果渲染为竣工报告中的确定性图审计 Markdown（本切片保持行为不变）。
  Input: 校验通过的 BuildTraceAuditSuccess — e.g., { ok: true, stats: {...}, audit: { acceptanceGaps: [], edgeCaseGaps: [], unownedCode: [], highFanInHotspots: [], buildDeltas: [] } }
  Output: 中文 Markdown 审计表格 — e.g., "### 确定性图审计（Deterministic Graph Audit）\n..."
```

### 影响范围

- 🟡 **修改**
  - `src/cw-build/validate_build_trace.mts` — 增加边拓扑三阶诊断、未知关系推荐、悬空引用/锚点/基线违例及覆盖缺口的可执行修复指引
  - `skills/cw-build/scripts/validate_build_trace.mjs` — 由 `npm run build:cw-build` 编译生成的脚本产物
  - `test/cw-build/validate_build_trace.test.mts` — 补充各类错误修复指引的单元测试与 CLI 验收测试，并验证合法图零回归

<details>
<summary>Agent Guardrails: Mechanical Details & File Layouts (Not Required for Human Review)</summary>

```text
1. 关系允许拓扑映射（单点维护常量 RELATION_TOPOLOGY_SUMMARY: Record<EdgeRelation, string>）：
   - realized_by:    "requirement (business) -> design (rule)"
   - bounded_by:     "requirement (business) -> design (edge_case)"
   - constrained_by: "requirement (business) -> design (tradeoff)"
   - implemented_by: "design (rule | edge_case) -> code (symbol)"
   - verified_by:    "requirement (business) -> test (acceptance), design (edge_case) -> test, or design (rule) -> test (unit | pbt)"
   - exercised_by:   "code (symbol) -> test (unit | pbt)"

2. 边拓扑诊断顺序（私有函数 formatTopologyViolationError）：
   - 常量 ALL_RELATION_LIST: EdgeRelation[] = ["realized_by", "bounded_by", "constrained_by", "implemented_by", "verified_by", "exercised_by"]
   - Step 1: isEdgeTopologyAllowed(toNode, fromNode, relation) === true
     -> Fix: reverse edge direction to { "from": "<to>", "to": "<from>", "relation": "<relation>" }.
   - Step 2: 过滤 ALL_RELATION_LIST 找出满足 isEdgeTopologyAllowed(fromNode, toNode, alt) 的关系
     -> Fix: change relation to "<alt>" ({ "from": "<from>", "to": "<to>", "relation": "<alt>" }).
   - Step 3: 过滤 ALL_RELATION_LIST 找出满足 isEdgeTopologyAllowed(toNode, fromNode, alt) 的关系
     -> Fix: reverse edge direction and change relation to "<alt>" ({ "from": "<to>", "to": "<from>", "relation": "<alt>" }).
   - Step 4: 常见端点子类误用提示：
     - requirement --verified_by--> test (非 acceptance): 提示将 "<to>" 的 kind 改为 "acceptance" 或关联到 acceptance 测试。
     - design (rule) --verified_by--> test (acceptance): 提示将 rule 关联到 unit/pbt 测试，或将父级 requirement 关联到 "<to>"。
     - design (tradeoff) 作为 implemented_by/verified_by 起点: 提示 tradeoff 节点仅接受来自 requirement 的 constrained_by 入边，请移除该边或调整节点 kind。
     - 其余情况: 提示移除该边，或调整两端节点 type/kind 以满足 Allowed 规则。

3. 候选测试节点收集（computeAuditMetrics 内）：
   - 预收集 acceptanceTestIds（type === "test" && kind === "acceptance"）与 allTestIds（type === "test"）。
   - 最多展示 MAX_SUGGESTED_IDS = 5 个，超出部分追加 `... (+${ids.length - 5} more)`。
   - 若列表为空，输出明确提示（如 `No acceptance test nodes exist yet — add a node with type "test" and kind "acceptance" first.`）。

4. 编译产物同步：
   - 修改 src/cw-build/validate_build_trace.mts 后，务必运行 `npm run build:cw-build` 同步更新 skills/cw-build/scripts/validate_build_trace.mjs。
```

</details>
