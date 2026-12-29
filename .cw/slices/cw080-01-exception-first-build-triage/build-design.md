# 01: 异常优先构建流水线与语义分诊

- **Approved Design**: `revision 1`
- **Source Commit**: `70c3720c95562d7ead98fdb3ccc9ef589180fe3d`

## 需人工关注

0 项需人工关注 — 所有硬门禁通过，可直接 Finish。
- 确定性审计软信号与结构偏差：`test_out_of_bounds` 0 项、`unownedCode` 0 项、`buildDeltas` 0 项、结构偏差 0 项。

## 结构偏差

无 — 实现与已批准设计（revision 1）完全一致，无结构偏差。

## 验证与覆盖

采用 **三重验证（Triple Verification）**：确定性图审计 + 自动化测试证据 + 独立 Verifier 语义复核。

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
| `C6` (`skills/cw-build/SKILL.md#exception-first-triage-protocol`) | 5 条设计 / 2 项需求 |
| `C2` (`src/cw-build/check_blast_radius.mts#checkBlastRadius`) | 3 条设计 / 1 项需求 |
| `C1` (`src/cw-build/check_blast_radius.mts#isTestFilePath`) | 2 条设计 / 1 项需求 |

**分支覆盖率摘要（`npm run test:coverage`）**：
- `src/cw-build/check_blast_radius.mts`：38.25% Stmts / 85.71% Branch（CLI 入口逻辑由编译产物 `skills/cw-build/scripts/check_blast_radius.mjs` 的 CLI 验收测试覆盖）。
- `src/cw-build/verify_build_design.mts`：73.21% Stmts / 82.4% Branch。

### 核心规则验证（自动化测试证据）

| 状态 | 规则/边界 | 测试文件 | 对应测试场景 |
| --- | --- | --- | --- |
| ✅ | `[D1]` 生产与测试越界硬软分离 | `test/cw-build/check_blast_radius.test.mts` | 验证多语言测试路径识别，以及仅纯测试越界时返回 `exit 0`、`stderr` 软警告和 JSON `test_out_of_bounds` |
| ✅ | `[D2]` 确定性审计前置顺序 | `test/cw-build/finish_build.test.mts` | 验证 `SKILL.md` 契约包含 `check_blast_radius.mjs`（含 `test_out_of_bounds`）与 `validate_build_trace.mjs` 前置审计流程 |
| ✅ | `[D3]` 硬失败不可被分诊豁免 | `test/cw-build/finish_build.test.mts` | 验证 `SKILL.md` 契约要求硬失败直接 `FAIL`、不可降级且仅 `PASS` 后原子替换 `trace.json` |
| ✅ | `[D4]` 软警告与偏差语义分诊 | `test/cw-build/finish_build.test.mts` | 验证 `SKILL.md` 契约定义 `Benign` / `Needs Attention` 分诊与零关注项文案（`0 items need attention` / `0 项需人工关注`） |
| ✅ | `[D5]` 异常置顶且正文不折叠 | `test/cw-build/verify_build_design.test.mts` | 验证 `## Needs Attention` / `## 需人工关注` 缺失/为空/错位报错，及验证矩阵区使用 `<details>` 折叠时报错拒绝 |

### 边界情况验证（自动化测试证据）

| 状态 | 规则/边界 | 测试文件 | 对应测试场景 |
| --- | --- | --- | --- |
| ✅ | `[EC1]` 生产与测试同时越界 | `test/cw-build/check_blast_radius.test.mts` | 同时改动未声明生产文件与测试文件时，返回 `exit 1`，JSON 同时填充两类数组且 `stderr` 列出两类信息 |
| ✅ | `[EC2]` 模糊路径与规范文档保守阻断 | `test/cw-build/check_blast_radius.test.mts` | `vitest.config.ts`、`src/testHelper.mts`、`src/contest.mts`、`specs/openapi.yaml`、`docs/spec/api.md` 均判定为非测试并归入 `out_of_bounds` |
| ✅ | `[EC3]` 绿地设计跳过越界检查 | `test/cw-build/check_blast_radius.test.mts` | 绿地设计下 `out_of_bounds` 与 `test_out_of_bounds` 均为空数组且 `exit 0` |
| ✅ | `[EC4]` 越界测试篡改断言或放宽检查 | `test/cw-build/finish_build.test.mts` | 验证 `SKILL.md` 明确要求此类越界测试不得归类为 `Benign`（测试作弊/静默回归直接 `FAIL`，否则列入 `Needs Attention`） |

### 独立 Verifier 语义复核

- ✅ 契约与追溯映射核验：对照 `git diff 24a84ad3..70c3720c` 逐项核对 `R1..R3`、`D1..D5`、`EC1..EC4`、`T1..T4` 与非目标约束，确认实现无契约违背、无测试作弊、`trace.build.tmp.json` 全部符号与测试用例锚点均与真实代码一致。
- ✅ 范围与工程纪律核验：8 个修改文件全部落在已批准影响范围内，无生产越界、无静默回归、无单调用方过度抽象，`test_out_of_bounds` 与 `unownedCode` 均为 0 项。

<details>
<summary>Machine-Verified Evidence (Not Required for Human Review)</summary>

- `npm run check`: exit 0 (`build` 4 tsconfigs, `typecheck`, `check:manifests` v0.7.6, `lint:ts` biome 31 files / 0 errors, `test:ts` 17 test files / 139 passed / 0 failed)
- `npm run test:coverage`: exit 0 (`src/cw-build/check_blast_radius.mts` 38.25% Stmts / 85.71% Branch; `src/cw-build/verify_build_design.mts` 73.21% Stmts / 82.4% Branch)
- `check_blast_radius.mjs`: exit 0 (`is_greenfield: false`, `out_of_bounds: []`, `test_out_of_bounds: []`, 8 modified files all declared)
- `validate_build_trace.mjs --design-trace .cw/slices/cw080-01-exception-first-build-triage/trace.json --markdown`: exit 0 (0 coverage gaps, 0 unowned code, 0 build deltas)
- Verbatim test cases verified:
  - `test/cw-build/check_blast_radius.test.mts`:
    - `isTestFilePath (unit) > identifies cross-language pure test directories and standard test filename patterns`
    - `isTestFilePath (unit) > conservatively treats ambiguous names, configs, and spec docs as non-test files`
    - `check_blast_radius.mjs (CLI acceptance) > exits 0 with soft warning on stderr and test_out_of_bounds when only undeclared test files changed`
    - `check_blast_radius.mjs (CLI acceptance) > exits 1 when both undeclared production and undeclared test files changed, reporting both lists`
    - `check_blast_radius.mjs (CLI acceptance) > skips out-of-bounds blocking for greenfield designs while still listing actual changed files`
    - `check_blast_radius.mjs (CLI acceptance) > classifies git renames independently for production vs test paths`
  - `test/cw-build/verify_build_design.test.mts`:
    - `validateBuildDesignMarkdown (unit) > rejects missing, empty, or misplaced Needs Attention / 需人工关注 top section`
    - `validateBuildDesignMarkdown (unit) > rejects collapsing the verification matrix with <details> before Machine-Verified Evidence`
    - `verify_build_design.mjs (CLI acceptance) > ignores untracked .cw/ files, derives changed_files from base_commit..HEAD, and writes verified state`
  - `test/cw-build/finish_build.test.mts`:
    - `cw-build standalone skill assets & zero-dependency scripts > ships SKILL.md covering v0.7.1 1+1 isolation, Blast Radius gate, verifier calibration, engineering discipline, and slimmed build-design`

</details>

## 交付文件

- 🟡 **修改**
  - `src/cw-build/check_blast_radius.mts`
  - `src/cw-build/verify_build_design.mts`
  - `skills/cw-build/SKILL.md`
  - `skills/cw-build/scripts/check_blast_radius.mjs`
  - `skills/cw-build/scripts/verify_build_design.mjs`
  - `test/cw-build/check_blast_radius.test.mts`
  - `test/cw-build/verify_build_design.test.mts`
  - `test/cw-build/finish_build.test.mts`

## 目标与范围

<details>
<summary>Unchanged from Approved Design</summary>

将构建阶段的确定性审计前置到独立 Verifier 之前，把生产代码越界与纯测试文件越界拆分处理：生产代码越界继续作为硬红灯阻断，纯测试文件越界降级为软警告并交由独立 Verifier 做语义分诊（`Benign` vs `Needs Attention`）。同时在聊天交付摘要与 `build-design.md` 顶部置顶「需人工关注（`Needs Attention`）」区块，完整正文与全绿验证矩阵继续保持展开不折叠。

**需求清单（R1..R3）**：
- **R1**: 影响范围门禁对生产代码越界保持硬红灯阻断，将纯测试文件越界作为全局默认规则降级为软警告（不新增配置开关），并把软警告清单透传给独立 Verifier。
- **R2**: 构建验证顺序调整为「确定性审计前置（影响范围检查 + 追溯图校验）→ 独立只读 Verifier 语义分诊 → 异常优先报告」；硬门禁不可豁免，仅软警告与结构偏差参与 `Benign` / `Needs Attention` 分诊，无异常时明确呈现零关注项。
- **R3**: 聊天交付摘要与 `build-design.md` 顶部均置顶呈现「需人工关注（`Needs Attention`）」区块；保留 `build-design.md` 文件名、完整正文与未折叠的全绿验证矩阵供代码审查使用。

</details>

## 用法

<details>
<summary>Unchanged from Approved Design</summary>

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
```

</details>

## 核心业务逻辑

<details>
<summary>Unchanged from Approved Design</summary>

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

</details>

## 前提与关键取舍

<details>
<summary>Unchanged from Approved Design</summary>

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

</details>

## 架构与数据

<details>
<summary>Unchanged from Approved Design</summary>

```ts
// --- src/cw-build/check_blast_radius.mts ---
export interface BlastRadiusReport {
  is_greenfield: boolean;
  declared: string[];
  modified: string[];
  added: string[];
  deleted: string[];
  out_of_bounds: string[];
  test_out_of_bounds: string[];
}

export function isTestFilePath(filePath: string): boolean;
export function checkBlastRadius(options: CheckBlastRadiusOptions): BlastRadiusReport;

// --- src/cw-build/verify_build_design.mts ---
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

</details>
