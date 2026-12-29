# 01: 异常优先构建流水线与语义分诊

## 目标与范围

将构建阶段的确定性审计前置到独立 Verifier 之前，把生产代码越界与纯测试文件越界拆分处理：生产代码越界继续作为硬红灯阻断，纯测试文件越界降级为软警告并交由独立 Verifier 做语义分诊（`Benign` vs `Needs Attention`）。同时在聊天交付摘要与 `build-design.md` 顶部置顶「需人工关注（`Needs Attention`）」区块，完整正文与全绿验证矩阵继续保持展开不折叠。

<details>
<summary>Extracted Requirements (R1..Rn)</summary>

- **R1**: 影响范围门禁对生产代码越界保持硬红灯阻断，将纯测试文件越界作为全局默认规则降级为软警告（不新增配置开关），并把软警告清单透传给独立 Verifier。
- **R2**: 构建验证顺序调整为「确定性审计前置（影响范围检查 + 追溯图校验）→ 独立只读 Verifier 语义分诊 → 异常优先报告」；硬门禁不可豁免，仅软警告与结构偏差参与 `Benign` / `Needs Attention` 分诊，无异常时明确呈现零关注项。
- **R3**: 聊天交付摘要与 `build-design.md` 顶部均置顶呈现「需人工关注（`Needs Attention`）」区块；保留 `build-design.md` 文件名、完整正文与未折叠的全绿验证矩阵供代码审查使用。

</details>

<details>
<summary>Agent Guardrails: Out of Scope / Non-Goals (Not Required for Human Review)</summary>

- 不修改 `build-design.md` 文件名（不更名为 `build-report.md`）。
- 不新增「纯测试越界」开关或任何可选配置项。
- 不修改 `validate_build_trace.mts` 的报错诊断文案（属于 `cw080-02-actionable-trace-diagnostics`）。
- 不修改 `finish_build.mts` 的测试命令门禁或收尾钩子（属于 `cw080-03-post-finish-hooks-and-test-cmd-gate`）。
- 不实现无头构建自动完结与外循环协议（属于 `cw080-04-headless-outer-loop-protocol`）。

</details>

## 用法

```text
# 1. 影响范围门禁：仅纯测试文件越界 -> exit 0 + stderr 软警告 + JSON 输出 test_out_of_bounds
$ node skills/cw-build/scripts/check_blast_radius.mjs .cw/slices/demo-slice/design.md
{
  "is_greenfield": false,
  "declared": ["src/rate_limiter.mts"],
  "modified": ["src/rate_limiter.mts"],
  "added": ["test/rate_limiter_edge.test.mts"],
  "deleted": [],
  "out_of_bounds": [],
  "test_out_of_bounds": ["test/rate_limiter_edge.test.mts"]
}
# stderr:
# [cw-build:blast-radius] TEST OUT OF BOUNDS (soft warning, 1 file):
#   - test/rate_limiter_edge.test.mts
# Pass to Independent Verifier for semantic triage (Benign vs Needs Attention).

# 2. 影响范围门禁：生产代码越界 -> exit 1 硬阻断
$ node skills/cw-build/scripts/check_blast_radius.mjs .cw/slices/demo-slice/design.md
# stdout: { ..., "out_of_bounds": ["package.json"], "test_out_of_bounds": [] }
# stderr: [cw-build:blast-radius] OUT OF BOUNDS (1 file): ...

# 3. 竣工报告校验：强制顶部存在非空 "## Needs Attention" / "## 需人工关注" 且验证矩阵未折叠
$ node skills/cw-build/scripts/verify_build_design.mjs .cw/slices/demo-slice/build-design.md \
  --test "npm run test:ts" --tested 12 --gaps 0
# 失败示例（缺少置顶区块）：
# [cw-build:verify] FAILED (1 issue) in .cw/slices/demo-slice/build-design.md:
#   1. Line 1: Missing required top section "## Needs Attention" (or "## 需人工关注") before "## Structural Delta" / "## 结构偏差".
```

```markdown
# 聊天摘要与 build-design.md 顶部置顶区块示例（零异常）
## 需人工关注

0 项需人工关注 — 所有硬门禁通过，可直接 Finish。
- 良性项已分诊（2 项）：`test/rate_limiter_edge.test.mts`（补强边界测试）、`src/index.mts` 导出胶水（未关联设计规则，无行为变更）。
```

## 核心业务逻辑

> 注意：以下是不可妥协的核心业务规则与边界约定，如有异议请在此直接提出。

### 核心规则

| 编号 | 规则 | 核心要求 |
| --- | --- | --- |
| `[D1]` | 生产与测试越界硬软分离 | 影响范围门禁将未声明的变更文件拆分为 `out_of_bounds`（生产/配置文件，非空则 `exit 1` 硬阻断）和 `test_out_of_bounds`（纯测试文件，仅输出软警告、`exit 0` 放行至 Verifier 分诊）；该行为为全局默认规则，不提供开关。 |
| `[D2]` | 确定性审计前置顺序 | Builder 提交代码后，必须先依次通过 `check_blast_radius.mjs`（无生产越界）与 `validate_build_trace.mjs`（基于临时文件 `trace.build.tmp.json` 校验无覆盖缺口、无需求篡改、无拓扑错误），再将确定性审计结果与 `git diff` 一并交给独立只读 Verifier。 |
| `[D3]` | 硬失败不可被分诊豁免 | 独立 Verifier 发现任意硬失败（契约违背、测试作弊或伪造追溯映射、生产范围蔓延/静默回归、单调用方抽象、漏删 `Prune / Retire` 目标）必须直接返回 **FAIL**，不得降级为 `Needs Attention` 或 `Benign`；仅在 Verifier 返回 **PASS** 后，Main 才可将 `trace.build.tmp.json` 原子替换至 `trace.json`。 |
| `[D4]` | 软警告与偏差语义分诊 | 独立 Verifier 必须对全部软警告（`test_out_of_bounds`、`unownedCode`）与结构偏差（`buildDeltas`、`Structural Delta`）逐项判定为 `Benign`（良性）或 `Needs Attention`（需人工关注）；无关注项时必须在报告与聊天摘要中明确写出零关注项（`0 项需人工关注` / `0 items need attention`）。 |
| `[D5]` | 异常置顶且正文不折叠 | 聊天交付摘要与 `build-design.md` 均须在最顶部置顶呈现 `## Needs Attention` / `## 需人工关注` 区块（紧随元数据头、位于 `## Structural Delta` / `## 结构偏差` 之前）；同时保留 `build-design.md` 文件名、完整正文与未折叠的全绿验证矩阵（仅机器命令日志维持折叠）。 |

### 业务边界情况

| 场景 / 条件 | 预期行为 |
| --- | --- |
| `[EC1]` 同一次提交中既改了未声明的生产文件，又新增了未声明的测试文件 | `check_blast_radius.mjs` 在 JSON 中同时填充 `out_of_bounds` 和 `test_out_of_bounds`，但以硬阻断优先返回 `exit 1`，并在 `stderr` 明确列出生产越界与测试软警告。 |
| `[EC2]` 路径名称模糊的文件或规范文档（如 `vitest.config.ts`、`src/testHelper.mts`、`src/contest.mts`、`specs/openapi.yaml`） | 保守判定为非测试文件，归入 `out_of_bounds` 硬阻断，绝不误降级为纯测试文件放行。 |
| `[EC3]` 绿地设计（`is_greenfield: true`）新增纯测试文件或生产文件 | 与现有绿地语义一致，跳过越界检查，`out_of_bounds` 与 `test_out_of_bounds` 均为空数组 `[]`，返回 `exit 0`。 |
| `[EC4]` 纯测试文件越界但内容修改了无关模块的断言或放宽了原有检查 | 独立 Verifier 在语义分诊时不得归类为 `Benign`：若构成测试作弊或静默回归则直接返回 **FAIL**，若属于需人工拍板的范围外测试改动则列入 `Needs Attention`。 |

<details>
<summary>Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist (Not Required for Human Review)</summary>

- [ ] 单元测试覆盖 `isTestFilePath` 的多语言典型路径（`test/`、`tests/`、`__tests__/`、`*.test.*`、`*.spec.*`、`*_test.*`、`*_spec.*`、`test_*.*`）及易误判路径（`src/contest.mts`、`src/latest.ts`、`vitest.config.ts`、`src/testHelper.mts`、`specs/openapi.yaml`、`docs/spec/api.md`）。
- [ ] Git 重命名（`R100`）场景下，旧路径与新路径各自独立判定是否属于测试文件与是否越界。
- [ ] `validateBuildDesignMarkdown` 校验：`## Needs Attention` / `## 需人工关注` 缺失、为空、或排在 `## Structural Delta` / `## 结构偏差` 之后均报错并给出准确行号。
- [ ] `validateBuildDesignMarkdown` 校验：`## Verification & Coverage` / `## 验证与覆盖` 中位于 `Machine-Verified Evidence` 之前的正文若包含 `<details>` 折叠块（例如将验证矩阵折叠），直接报错拒绝。
- [ ] 现有单测夹具（`verify_build_design.test.mts`、`finish_build.test.mts`）同步更新以包含置顶 `## Needs Attention` / `## 需人工关注` 区块，并新增 `skills/cw-build/SKILL.md` 契约测试覆盖异常优先顺序、语义分诊规则与聊天摘要置顶要求。
- [ ] 编译产出 `skills/cw-build/scripts/*.mjs` 保持零外部依赖，通过 `npm run check`（build + typecheck + manifests + lint + vitest）。

</details>

## 前提与关键取舍

> 注意：请先确认以下默认假设与不可逆选择，如有异议请在阅读架构前提出。

### 假设

| 默认假设 | 备选方案 | 若判断错误的影响 |
| --- | --- | --- |
| `[T1]` 采用跨语言保守路径规则识别纯测试文件（专用测试目录段或标准测试文件名模式），未命中一律按生产文件硬阻断。 | 仅识别 JS/TS 的 `*.test.*`，或解析文件内容 AST 判断是否为测试。 | 极少数非标准命名的测试文件（如 `src/myChecks.ts`）会被硬阻断，需在 `design.md` 的影响范围中显式声明；不会导致生产代码漏网。 |
| `[T2]` 由 Builder 在调用独立 Verifier 之前生成 `trace.build.tmp.json` 并先跑 `validate_build_trace.mjs`，再由独立 Verifier 核验映射真实性并完成分诊。 | 保持由 Verifier 生成 `trace.build.tmp.json`，再二次调用 Verifier 对 `unownedCode` 做分诊。 | 若 Builder 试图在 `trace.build.tmp.json` 中伪造映射，独立 Verifier 会对照 `git diff` 直接判 **FAIL**；相比二次调用 Verifier，省去一轮完整上下文开销。 |

### 不可逆取舍

| 决策点 | 选择方案 | 备选方案 | 理由与代价 |
| --- | --- | --- | --- |
| `[T3]` `check_blast_radius.mjs` 的 JSON 输出契约 | 在现有字段旁新增 `test_out_of_bounds: string[]`，保留 `out_of_bounds` 专指生产越界且仅在其非空时 `exit 1`。 | 把测试越界合并进 `out_of_bounds` 或拆成嵌套对象 `warnings.test_files`。 | 下游脚本与 `cw080-04` 外循环可直接按顶层数组消费，向后兼容现有字段名；代价是旧调用方若只看 `exit 0` 不读 `test_out_of_bounds`，会忽略软警告（因此由 `SKILL.md` 强制透传给 Verifier）。 |
| `[T4]` `build-design.md` 顶部区块结构契约 | 将 `## Needs Attention` / `## 需人工关注` 设为 `verify_build_design.mjs` 强制校验的第一个 `##` 章节，并禁止在 `## Verification & Coverage` 矩阵区使用 `<details>` 折叠。 | 仅通过 `SKILL.md` 提示词软约定，不在校验脚本中强制检查。 | 确定性门禁保证 `cw080-04` 无头外循环与人类审查每次都能稳定在第一屏看到异常汇总和展开的验证矩阵；代价是现有测试夹具与旧版 `build-design.md` 模板需一次性同步补齐该区块。 |

## 架构与数据

```ts
// --- src/cw-build/check_blast_radius.mts ---

// Responsibility: 表示影响范围门禁的结构化审计结果，将生产硬越界与纯测试软越界分离透传给下游 Verifier
export interface BlastRadiusReport {
  is_greenfield: boolean;
  declared: string[];
  modified: string[];
  added: string[];
  deleted: string[];
  out_of_bounds: string[];
  test_out_of_bounds: string[];
}

// Responsibility: 保守判定相对路径是否属于纯测试文件（未命中一律按生产文件处理）
// Input: normalized POSIX relative path — e.g., "test/cw-build/check_blast_radius.test.mts" 或 "src/contest.mts"
// Output: boolean — e.g., true（纯测试文件）或 false（生产/配置文件）
export function isTestFilePath(filePath: string): boolean;

// Responsibility: 对比 base_commit..HEAD 与 design.md 影响范围，拆分生产硬越界与纯测试软越界
// Input: CheckBlastRadiusOptions — e.g., { draftPath: ".cw/slices/demo-slice/design.md" }
// Output: BlastRadiusReport — e.g., { ..., out_of_bounds: [], test_out_of_bounds: ["test/edge.test.mts"] }
export function checkBlastRadius(options: CheckBlastRadiusOptions): BlastRadiusReport;

// --- src/cw-build/verify_build_design.mts ---

// Responsibility: 校验 build-design.md 元数据、置顶 Needs Attention 区块、未折叠验证矩阵与完整保留设计节
// Input: content: string, options: ValidateBuildDesignOptions — e.g., markdown 文本与 { expectedRevision: 1, expectedCommit: "c4f912a3e8b7451290ab34cd56ef789012345678" }
// Output: ValidationResult — e.g., { ok: false, issues: [{ line: 1, message: 'Missing required top section "## Needs Attention" (or "## 需人工关注")...' }] }
export function validateBuildDesignMarkdown(
  content: string,
  options: ValidateBuildDesignOptions,
): ValidationResult;
```

```mermaid
flowchart TD
  A["Builder 提交代码"] --> B["check_blast_radius.mjs"]
  B -->|"out_of_bounds 非空 (exit 1)"| H1["硬红灯: 回滚生产越界或退回设计"]
  B -->|"仅 test_out_of_bounds 或全绿 (exit 0)"| C["Builder 生成 trace.build.tmp.json 并跑 validate_build_trace.mjs"]
  C -->|"覆盖缺口/篡改/拓扑错 (exit 1)"| H2["硬红灯: 保留原 trace.json 并修复"]
  C -->|"通过 (exit 0, 含软信号)"| D["独立只读 Verifier 语义复核与分诊"]
  D -->|"硬失败 (契约/作弊/回归等)"| H3["FAIL: 丢弃临时图并回修"]
  D -->|"PASS: 完成 Benign vs Needs Attention 分诊"| E["原子替换 trace.json 并生成 build-design.md"]
  E --> F["verify_build_design.mjs 校验置顶区与未折叠矩阵"]
  F --> G["聊天摘要置顶 Needs Attention 等待人类决策"]
```

### 影响范围

- 🟡 **修改**
  - `src/cw-build/check_blast_radius.mts` — 新增 `isTestFilePath` 与 `test_out_of_bounds` 字段，仅生产越界 `exit 1`，纯测试越界输出软警告并 `exit 0`。
  - `src/cw-build/verify_build_design.mts` — 强制校验置顶 `## Needs Attention` / `## 需人工关注` 区块（位置、非空）及验证矩阵区不使用 `<details>` 折叠。
  - `skills/cw-build/SKILL.md` — 更新构建流水线为「确定性审计前置 → 独立 Verifier 语义分诊 → 异常优先报告」，定义 `Benign` / `Needs Attention` 分诊规则以及 `build-design.md` 与聊天摘要顶部置顶格式。
  - `skills/cw-build/scripts/check_blast_radius.mjs` — 由 `npm run build:cw-build` 同步编译生成。
  - `skills/cw-build/scripts/verify_build_design.mjs` — 由 `npm run build:cw-build` 同步编译生成。
  - `test/cw-build/check_blast_radius.test.mts` — 新增纯测试文件识别、软警告 `exit 0`、混合越界 `exit 1` 等单元测试与 CLI 验收测试。
  - `test/cw-build/verify_build_design.test.mts` — 更新夹具并新增置顶 `Needs Attention` 与未折叠矩阵校验测试。
  - `test/cw-build/finish_build.test.mts` — 同步夹具中的 `build-design.md` 置顶区块，并扩展 `SKILL.md` 契约断言覆盖异常优先流水线与分诊规则。

<details>
<summary>Agent Guardrails: Mechanical Details & File Layouts (Not Required for Human Review)</summary>

```text
1. 纯测试文件路径匹配规则（POSIX 规范化后的相对路径，全部忽略大小写目录段或按精确文件名模式）：
   - 测试目录段：/(?:^|\/)(?:test|tests|__tests__)\//i（不将 spec/ 或 specs/ 目录整体视为测试目录，避免误放行 specs/openapi.yaml、docs/spec/* 等规范文档；Ruby RSpec 等目录内的 *_spec.* / *.spec.* 仍由下方文件名模式命中）
   - 测试文件名模式（仅匹配 basename）：
     - /\.(?:test|spec)\.[^./]+$/i        # e.g., foo.test.mts, bar.spec.tsx
     - /(?:_test|_spec)\.[^./]+$/i        # e.g., auth_test.go, parser_test.py, user_spec.rb
     - /^test_[^/]+\.[^./]+$/i            # e.g., test_auth.py, test_cli.sh
   - 以上均不命中 -> 归类为非测试（生产/配置/规范）文件。

2. check_blast_radius.mjs stderr 输出格式：
   - 存在 out_of_bounds：
     [cw-build:blast-radius] OUT OF BOUNDS (<N> file(s)):
       - <path>
     Revert unrelated edits or justify each file in Structural Delta.
   - 存在 test_out_of_bounds（无论是否同时存在 out_of_bounds 均打印）：
     [cw-build:blast-radius] TEST OUT OF BOUNDS (soft warning, <M> file(s)):
       - <path>
     Pass to Independent Verifier for semantic triage (Benign vs Needs Attention).
   - 退出码：out_of_bounds.length > 0 ? 1 : 0。

3. verify_build_design.mts 校验规则补充：
   - NEEDS_ATTENTION_HEADING = { en: "Needs Attention", zh: "需人工关注" }
   - 必须存在，且必须是首个 ## 章节（位于 Structural Delta / 结构偏差 之前），且章节正文去空白后非空。
   - 在 Verification & Coverage / 验证与覆盖 章节内、Machine-Verified Evidence 之前的行（排除代码块与行内代码）不得出现 <details 标签，确保全绿验证矩阵不默认折叠。

4. skills/cw-build/SKILL.md 关键契约锚点：
   - 明确写明前置确定性审计顺序（先 check_blast_radius.mjs 与 validate_build_trace.mjs，再调用独立 Verifier）。
   - 明确定义 Benign 与 Needs Attention 分诊边界，要求无异常时明确呈现 0 项需人工关注 / 0 items need attention。
   - 明确要求聊天摘要第一屏与 build-design.md 顶部均置顶 Needs Attention / 需人工关注，且 build-design.md 全绿验证矩阵与正文不默认折叠。
```

</details>
