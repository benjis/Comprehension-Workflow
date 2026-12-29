# 02: 追溯图校验可执行报错指引

- **Approved Design**: `revision 1`
- **Source Commit**: `796046a453baf6d40b7a432e7d888cdaa1796aab`

## 需人工关注

0 项需人工关注 — 所有硬门禁通过，可直接 Finish。

## 结构偏差

无 — 实现与已批准设计（revision 1）完全一致，无结构偏差。

## 验证与覆盖

> 本节执行三重验证（确定性图审计 + 自动化测试证据 + 独立 Verifier 语义复核）。

### 确定性图审计（Deterministic Graph Audit）

| 检查项 | 状态 | 说明 |
| --- | --- | --- |
| 测试覆盖缺口 | ✅ 全部覆盖 | 0 个需求缺验收测试，0 个边界缺测试 |
| 未关联设计的代码 | ✅ 无 | 所有新增/修改代码均已关联设计规则 |
| 实现期设计调整 | ✅ 无 | 未在实现期新增设计微调 |

#### 重点审阅代码

> 以下代码被多条设计规则共同依赖，改一处影响面最大，建议优先审阅。

| 符号与位置 | 影响范围 |
| --- | --- |
| `C7` (`src/cw-build/validate_build_trace.mts#computeAuditMetrics`) | 2 条设计 / 2 项需求 |
| `C1` (`src/cw-build/validate_build_trace.mts#formatTopologyViolationError`) | 2 条设计 / 1 项需求 |
| `C3` (`src/cw-build/validate_build_trace.mts#parseAndValidateEdges`) | 2 条设计 / 1 项需求 |

**分支覆盖率（v8 coverage）**：`src/cw-build/validate_build_trace.mts` — Statements `80.43%` | Branches `82.17%` | Functions `88.88%` | Lines `80.43%`（未覆盖行主要为 CLI `main()` 入口及文件系统 I/O 异常分支，已由子进程 CLI 验收测试验证）。

### 核心规则验证（自动化测试证据）

| 状态 | 规则/边界 | 测试文件 | 对应测试场景 |
| --- | --- | --- | --- |
| ✅ | `[D1]` 拓扑错误三阶自动诊断 | `test/cw-build/validate_build_trace.test.mts` | 验证全部 6 种关系的反转边、同向错关系、反转+错关系及端点子类不兼容（`requirement->unit`、`rule->acceptance`、`tradeoff->code`、通用兜底）均输出 `Allowed` 与可直接复制的 `Fix:` |
| ✅ | `[D2]` 覆盖缺口给出可直接写入的边模板 | `test/cw-build/validate_build_trace.test.mts` | 验证需求验收缺口与边界直接测试缺口均输出 JSON 边模板及候选测试列表（含无候选测试时的创建指引） |
| ✅ | `[D3]` 悬空引用、锚点与基线违例均附修复动作 | `test/cw-build/validate_build_trace.test.mts` | 验证未知关系推荐/清单、非法 `anchor` 回显与示例、悬空引用检查提示及 `--design-trace` 需求删改增的 `Fix:` 指引 |
| ✅ | `[D4]` 合法图与既有契约零回归 | `test/cw-build/validate_build_trace.test.mts` | 验证合法图返回结构、`stats`、`audit`、`--markdown` 输出、退出码及 CLI 失败 JSON 关键词与结构完全零回归 |

### 边界情况验证（自动化测试证据）

| 状态 | 规则/边界 | 测试文件 | 对应测试场景 |
| --- | --- | --- | --- |
| ✅ | `[EC1]` 边方向写反且关系同时写错 | `test/cw-build/validate_build_trace.test.mts` | 验证 `EC1 --realized_by--> R1` 与 `UT1 --verified_by--> C1` 一步到位推荐反转并换关系的完整边 JSON |
| ✅ | `[EC2]` 候选测试节点超过 5 个时截断 | `test/cw-build/validate_build_trace.test.mts` | 验证候选验收测试（7 个）与全部测试（8 个）均截断至前 5 个并追加 `... (+N more)` |
| ✅ | `[EC3]` 节点因 schema 错误被跳过导致后续边悬空 | `test/cw-build/validate_build_trace.test.mts` | 验证 `C1` 因非法 `anchor` 被跳过后，后续引用边报错提示检查节点定义或上游节点跳过错误 |
| ✅ | `[EC4]` 存在 `unownedCode` 但无硬错误 | `test/cw-build/validate_build_trace.test.mts` | 验证存在未关联设计代码时继续返回 `ok: true` 并在 `audit.unownedCode` 与 Markdown 中如实报告 |

### 独立 Verifier 语义复核

- ✅ **契约全量覆盖（R1–R2, D1–D4, EC1–EC4, T1）**：`formatTopologyViolationError` 按四阶诊断输出带 `Allowed` 与 `Fix:` 的指引；覆盖缺口、未知关系、悬空引用、非法 `anchor` 与 `--design-trace` 需求篡改均具备可执行修复建议，且未破坏任何合法图契约与既有定位关键词。
- ✅ **测试真实性与代码整洁度**：既有 11 项测试零删改，新增 7 项单元测试与 1 项 CLI 验收测试均通过真实输入断言；改动严格落在声明的 3 个文件内，无生产追溯注释（如 `// [R1]`）与单调用方过度抽象。

<details>
<summary>Machine-Verified Evidence (Not Required for Human Review)</summary>

- `npm run check` (`npm run build && npm run typecheck && npm run check:manifests && npm run lint:ts && npm run test:ts`): exit 0 — 17 test files, 140 passed (19 passed in `test/cw-build/validate_build_trace.test.mts`).
- `npm run test:coverage`: exit 0 — `src/cw-build/validate_build_trace.mts`: 80.43% Stmts, 82.17% Branch, 88.88% Funcs, 80.43% Lines.
- `check_blast_radius.mjs`: exit 0 — `out_of_bounds: []`, `modified: ["skills/cw-build/scripts/validate_build_trace.mjs", "src/cw-build/validate_build_trace.mts", "test/cw-build/validate_build_trace.test.mts"]`.
- `validate_build_trace.mjs --design-trace --markdown`: exit 0 — 0 acceptance gaps, 0 edge case gaps, 0 unowned code, 0 build deltas.
- Verbatim test cases in `test/cw-build/validate_build_trace.test.mts`:
  - `validateBuildTrace (unit) > accepts a valid full trace graph including indirect R* -> EC* -> AT* acceptance coverage and untested T*`
  - `validateBuildTrace (unit) > blocks when a requirement has no direct or indirect acceptance test`
  - `validateBuildTrace (unit) > blocks when an edge_case has no direct verified_by test even if its implemented code has a unit test`
  - `validateBuildTrace (unit) > blocks when requirements are deleted, modified, or added compared to --design-trace, or slice mismatches`
  - `validateBuildTrace (unit) > reports Unowned Code warnings, High Fan-In Hotspots, and Build Delta Summary together while returning ok: true`
  - `validateBuildTrace (unit) > caps highFanInHotspots to Top 3 sorted by fan-in descending when more than 3 symbols qualify`
  - `validateBuildTrace (unit) > omits highFanInHotspots section when all symbols have identical fan-in with no standout hotspot`
  - `validateBuildTrace (unit) > passes cleanly for a docs/prompt slice with zero code nodes`
  - `validateBuildTrace (unit) > rejects schema violations, invalid anchors, dangling edges, topology mismatches, and duplicate edges`
  - `validateBuildTrace (unit) > diagnoses reversed edge direction across all 6 relations with copy-pasteable Fix JSON`
  - `validateBuildTrace (unit) > diagnoses wrong relation in same direction and recommends the exact valid relation`
  - `validateBuildTrace (unit) > diagnoses combined reversed direction + wrong relation in one step`
  - `validateBuildTrace (unit) > gives targeted endpoint mismatch hints for requirement->unit, rule->acceptance, tradeoff->code, and generic mismatches`
  - `validateBuildTrace (unit) > recommends a valid relation or lists all 6 relations for unknown relation names`
  - `validateBuildTrace (unit) > includes actionable edge templates and candidate test lists (with >5 truncation and empty-test hint) for coverage gaps`
  - `validateBuildTrace (unit) > includes actionable Fix hints for invalid anchors, dangling edges from skipped nodes, and --design-trace tampering`
  - `validate_build_trace.mjs (CLI acceptance) > exits 0 with JSON output on valid trace + --design-trace, and exits 0 with Markdown on --markdown`
  - `validate_build_trace.mjs (CLI acceptance) > exits 1 with structured JSON errors on hard gate failure or missing CLI argument`
  - `validate_build_trace.mjs (CLI acceptance) > outputs actionable Fix guidance in CLI JSON errors for reversed edges, wrong relations, and coverage gaps`

</details>

## 交付文件

- 🟡 **修改**
  - `src/cw-build/validate_build_trace.mts`
  - `skills/cw-build/scripts/validate_build_trace.mjs`
  - `test/cw-build/validate_build_trace.test.mts`

## 目标与范围

<details>
<summary>Unchanged from Approved Design</summary>

增强构建收尾阶段追溯图校验器（`validate_build_trace`）的错误诊断信息。当追溯图出现边方向写反、关系选错、端点类型不匹配、覆盖缺口、悬空引用、锚点非法或需求基线篡改时，校验报错直接指出问题节点与可执行修复动作，让代理无需翻阅校验源码即可一次修好。合法追溯图的校验判定、输出结构与通过结果完全保持不变。

</details>

## 用法

<details>
<summary>Unchanged from Approved Design</summary>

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

</details>

## 核心业务逻辑

<details>
<summary>Unchanged from Approved Design</summary>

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

</details>

## 前提与关键取舍

<details>
<summary>Unchanged from Approved Design</summary>

### 假设

| 假设（默认采用） | 备选方案 | 若判断错误的影响 |
| --- | --- | --- |
| `[T1]` 修复指引直接嵌入现有 `errors: string[]` 每条消息尾部（以 `Fix: ...` 呈现），不新增结构化 `hints` 字段。 | 新增顶层 `diagnostics: { message, fix }[]` 字段与 `errors` 并存。 | 若下游外循环需要程序化拆解建议动作而非交给 LLM 阅读，后续需再扩展返回结构；但当前消费方均为代理与人类，纯字符串最简洁且零破坏。 |

### 不可逆取舍

无 — 本切片仅增强错误文案，不涉及持久化 Schema、外部契约变更或新增运行时依赖，所有改动均完全可逆。

</details>

## 架构与数据

<details>
<summary>Unchanged from Approved Design</summary>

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

</details>
