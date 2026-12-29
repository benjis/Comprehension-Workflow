# 04: 面向外循环的无头协作协议

- **Approved Design**: `revision 1`
- **Source Commit**: `e533226a1a1ba6911b8c9d6f52cea5c7c67395b0`

## 需人工关注

0 项需人工关注 — 所有硬门禁通过，可直接 Finish。

## 结构偏差

无 — 实现与已批准设计（revision 1）完全一致，无结构偏差。

## 验证与覆盖

本切片已通过 **三重验证（Triple-Layer Verification）**：确定性门禁与全量自动化测试（17 个测试文件、167/167 通过）+ 确定性图审计（0 缺口）+ 独立 clean-context Verifier 语义复核。

- **分支覆盖率摘要（Vitest V8）**：
  - `src/cw-design/validator.mts`：90.06% Branch（94.54% Stmts / 100% Funcs；覆盖路径标记校验与 `### Blast Radius` 强校验正反分支）
  - `src/cw-build/check_blast_radius.mts`：91.3% Branch（41.66% Stmts / 42.85% Funcs；CLI 验收测试以子进程执行编译产物 `.mjs`，单测覆盖核心解析分支）
  - `src/cw-build/finish_build.mts`：75.48% Branch（69.09% Stmts / 88.23% Funcs；覆盖 `--headless`、`CW_HEADLESS` 与 `inspectNeedsAttentionSection` 保守分支）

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
| `C6` (`src/cw-build/finish_build.mts#finishBuild`) | 4 条设计 / 2 项需求 |
| `C7` (`skills/cw-design/SKILL.md#Headless Mode Protocol`) | 4 条设计 / 1 项需求 |
| `C4` (`src/cw-build/finish_build.mts#inspectNeedsAttentionSection`) | 3 条设计 / 2 项需求 |

### 核心规则验证（自动化测试证据）

| 状态 | 规则/边界 | 测试文件 | 对应测试场景 |
| --- | --- | --- | --- |
| ✅ | `[D1]` 影响范围路径格式强校验 | `test/cw-design/validator.test.mts`, `test/cw-build/check_blast_radius.test.mts` | 验证合法反引号 POSIX 路径/根目录无后缀文件/目录/通配符放行，拒绝裸路径、编号列表、代码块与非法路径（`AT1`、`UT1`–`UT4`） |
| ✅ | `[D2]` 无头设计单轮 Blocker 消化 | `test/cw-design/skill_contract.test.mts` | 断言 `cw-design` 协议限制最多 1 轮仅消化已采纳 `🔴 Blocker` 并保留 `🟡 Tradeoff`（`AT2`） |
| ✅ | `[D3]` 无头设计绝不自动批准 | `test/cw-design/skill_contract.test.mts` | 断言无头设计禁止写入 `trace.json` 或调用 `approve_design.mjs`（`AT2`） |
| ✅ | `[D4]` 无头构建零关注自动完结 | `test/cw-build/finish_build.test.mts` | 验证 `--headless` 与 `CW_HEADLESS=1` 在中英文零关注且 `gaps == 0` 时自动落盘 `completed`（`AT3`、`UT6`） |
| ✅ | `[D5]` 无头构建存在关注项拒绝完结 | `test/cw-build/finish_build.test.mts` | 验证 `--headless` 或 `CW_HEADLESS=1`/`true` 在非零关注或 `gaps > 0` 时拦截返回 `exit 1` 且保持 `verified`（`AT4`、`UT5`、`UT6`） |

### 边界情况验证（自动化测试证据）

| 状态 | 规则/边界 | 测试文件 | 对应测试场景 |
| --- | --- | --- | --- |
| ✅ | `[EC1]` 混写绿地豁免与路径条目，或空分组无路径子项 | `test/cw-design/validator.test.mts` | 校验两种非法组合均被 `validateDraft` 报错拒绝（`UT3`） |
| ✅ | `[EC2]` 无头设计仅含 `🟡 Tradeoff` 或 `Reject` 项时 0 轮退出 | `test/cw-design/skill_contract.test.mts` | 契约断言 0 轮退出并保留 `design.md` 原样交由外循环人工审批（`AT2`） |
| ✅ | `[EC3]` 第 1 轮消化引入格式错误仅原地修复且不重跑对抗审阅 | `test/cw-design/skill_contract.test.mts` | 契约断言格式修复属于同一轮且绝不重跑对抗审阅（`AT2`） |
| ✅ | `[EC4]` 首行写 0 关注但下方混入非良性项或 `gaps > 0` 保守拦截；良性分诊放行 | `test/cw-build/finish_build.test.mts` | 覆盖中英文良性列表/表格放行，以及混入 `⚠️`/非良性列表/表格行与 `gaps > 0` 保守拦截（`AT4`、`UT5`） |
| ✅ | `[EC5]` 交互模式存在 `Needs Attention` 项时允许人类显式 `Finish` | `test/cw-build/finish_build.test.mts` | 验证未传 `--headless` 且未设 `CW_HEADLESS` 时正常落盘 `completed`（`AT5`） |

### 独立 Verifier 语义复核

- ✅ **契约一致性（R1–R4 / D1–D5 / EC1–EC5 / T1–T4）**：`validator.mts`、`check_blast_radius.mts`、`finish_build.mts`、对应 `.mjs` 编译产物及 `SKILL.md` / `design-draft.md` 均严格兑现设计契约与安全边界。
- ✅ **测试真实性与范围洁净度**：`trace.json` 中全部 8 个代码锚点（`C1`–`C8`）与 11 个测试锚点（`AT1`–`AT5`、`UT1`–`UT6`）均在 `slice.diff` 中真实存在，13 个修改文件完全落于声明影响范围内（`out_of_bounds: []`、`test_out_of_bounds: []`），生产代码无追踪注释污染。

<details>
<summary>Machine-Verified Evidence (Not Required for Human Review)</summary>

- **Gate Command**: `npm run check` (`build` + `typecheck` + `check:manifests` + `lint:ts` + `test:ts`) — EXIT 0, 17 test files, 167/167 passed.
- **Coverage Command**: `npm run test:coverage` (Vitest V8):
  - `src/cw-design/validator.mts`: 94.54% Stmts | 90.06% Branch | 100% Funcs | 94.54% Lines
  - `src/cw-build/check_blast_radius.mts`: 41.66% Stmts | 91.3% Branch | 42.85% Funcs | 41.66% Lines
  - `src/cw-build/finish_build.mts`: 69.09% Stmts | 75.48% Branch | 88.23% Funcs | 69.09% Lines
- **Blast Radius Gate**: `check_blast_radius.mjs` — `is_greenfield: false`, `out_of_bounds: []`, `test_out_of_bounds: []`, 13 modified, 0 added, 0 deleted.
- **Trace Audit Gate**: `validate_build_trace.mjs --markdown` — EXIT 0 (0 coverage gaps, 0 unlinked code nodes, 0 implementation-time design changes).
- **Verbatim Test Names**:
  - `test/cw-design/validator.test.mts`:
    - `rejects malformed Blast Radius paths via CLI with line numbers and exits 1`
    - `validates individual Blast Radius path tokens for repo-relative POSIX paths and root extensionless files`
    - `accepts valid Blast Radius entries including root files, globs, dir prefixes, and trailing inline code`
    - `rejects malformed Blast Radius entries (bare paths, numbered lists, code blocks, invalid paths, empty groups, and mixed escape hatch)`
  - `test/cw-design/skill_contract.test.mts`:
    - `defines Headless Mode Protocol in cw-design SKILL.md and backtick-wrapped Blast Radius paths in design-draft.md`
  - `test/cw-build/check_blast_radius.test.mts`:
    - `extracts common root extensionless filenames such as Dockerfile, Makefile, and LICENSE`
  - `test/cw-build/finish_build.test.mts`:
    - `auto-finishes with --headless or CW_HEADLESS=1 when Needs Attention is zero and gaps == 0 (EN and ZH)`
    - `blocks completion in --headless or CW_HEADLESS=1/true when Needs Attention is non-zero or gaps > 0 without mutating state.json`
    - `allows interactive finish without --headless or CW_HEADLESS even when Needs Attention items exist`
    - `conservatively inspects Needs Attention sections for zero vs non-zero attention items`
    - `ships SKILL.md covering v0.7.1 1+1 isolation, Blast Radius gate, verifier calibration, engineering discipline, and slimmed build-design`

</details>

## 交付文件

- 🟡 **Modified**
  - `src/cw-design/validator.mts` — 新增 `validateBlastRadiusPathToken` 与 `### Blast Radius` / `### 影响范围` 路径格式强校验逻辑
  - `src/cw-build/check_blast_radius.mts` — 同步支持常见根目录无后缀文件名（如 `Dockerfile`、`Makefile`、`LICENSE`）
  - `src/cw-build/finish_build.mts` — 新增 `--headless` 参数与 `CW_HEADLESS` 环境变量支持、`inspectNeedsAttentionSection` 零关注保守校验与拦截逻辑
  - `skills/cw-design/SKILL.md` — 补充影响范围反引号路径规范与 `cw-design` 无头协作协议
  - `skills/cw-design/assets/design-draft.md` — 更新 `### Blast Radius` 模板示例为反引号包裹路径格式
  - `skills/cw-build/SKILL.md` — 补充 `cw-build` 无头协作协议（零关注自动完结与异常拦截升级）
  - `skills/cw-design/scripts/validator.mjs` — 编译产物
  - `skills/cw-build/scripts/check_blast_radius.mjs` — 编译产物
  - `skills/cw-build/scripts/finish_build.mjs` — 编译产物
  - `test/cw-design/validator.test.mts` — 新增影响范围路径校验单元测试与 CLI 验收测试
  - `test/cw-design/skill_contract.test.mts` — 扩展无头设计协议与模板路径契约测试
  - `test/cw-build/check_blast_radius.test.mts` — 新增常见根目录无后缀文件名解析单测
  - `test/cw-build/finish_build.test.mts` — 新增无头完结放行/拦截、交互模式不受影响、零关注保守解析及 `cw-build` 协议契约测试

## 目标与范围

<details>
<summary>Unchanged from Approved Design</summary>

让 `cw-design` 与 `cw-build` 原生支持外循环编排器（如 `cw-loop`）的无头驱动模式，并收紧设计阶段的影响范围路径格式校验。设计阶段在校验通过后，无头模式下仅对对抗审阅明确建议采纳的 `🔴 Blocker` 最多自动原地消化 1 轮并干净退出（绝不自动批准）；构建阶段在无头模式下仅当「需人工关注」为 0 且所有硬门禁通过时自动完结落盘，存在任何需关注项时拒绝自动完结并暴露给外循环由人类拍板。

- **R1**: 设计校验（`validate_draft.mjs`）强制校验 `### Blast Radius` / `### 影响范围` 中的路径条目格式规范（反引号包裹的仓库相对 POSIX 路径，或合法绿地豁免语句），确保外循环并发分波与影响范围门禁稳定解析而不误降级。
- **R2**: 无头设计模式下，遇到对抗审阅明确建议采纳（`Accept`）的 `🔴 Blocker` 时，最多自动原地修订 1 轮并重新通过设计校验后即干净退出；保留所有 `🟡 Tradeoff` 与未采纳项交由外循环人工审批，绝不等待终端交互，也绝不自动生成 `trace.json` 或执行批准锁定脚本。
- **R3**: 无头构建模式下，当所有硬门禁通过、`gaps == 0` 且独立 Verifier 判定「需人工关注」为 0 时，自动调用完结门禁完成切片收尾、落盘 `status: "completed"` 并触发非阻断收尾钩子后干净退出。
- **R4**: 无头构建模式下，只要存在任何「需人工关注」项（或 `gaps > 0`），协议与确定性门禁均拒绝自动完结，保持状态为 `verified` 并将异常项置顶暴露给外循环等待人工介入。

</details>

## 用法

<details>
<summary>Unchanged from Approved Design</summary>

```text
# 1. 设计校验：强制规范影响范围路径格式
$ node skills/cw-design/scripts/validate_draft.mjs .cw/slices/demo-slice/design.md
[cw-design:validate] OK (.cw/slices/demo-slice/design.md)

# 失败示例（未加反引号、纯文本描述或非法路径）：
$ node skills/cw-design/scripts/validate_draft.mjs .cw/slices/bad-blast/design.md
[cw-design:validate] FAILED (2 issues) in .cw/slices/bad-blast/design.md:
  1. Line 88: Blast Radius entry must start with a backtick-wrapped repo-relative POSIX path (e.g., - `src/module/file.ts` — reason).
  2. Line 89: Invalid Blast Radius path "../outside.ts" — must be a repo-relative POSIX path without leading "./", "/", "..", backslashes, or spaces.
Fix the issues above and re-run validate_draft.mjs.

# 2. 无头构建自动完结（--headless 或 CW_HEADLESS=1，Needs Attention == 0 且 gaps == 0 -> 落盘 completed，exit 0）
$ CW_HEADLESS=1 node skills/cw-build/scripts/finish_build.mjs .cw/slices/demo-slice/build-design.md --headless
{
  "slice_id": "demo-slice",
  "status": "completed",
  "completed_at": "2026-12-29T08:30:00.000Z",
  "post_finish_hooks": []
}

# 3. 无头构建异常拦截（存在 Needs Attention 项 -> 拒绝完结，保持 verified，exit 1）
# 即使遗漏 --headless，只要外循环进程设置了 CW_HEADLESS=1 仍会被确定性拦截
$ CW_HEADLESS=1 node skills/cw-build/scripts/finish_build.mjs .cw/slices/demo-slice/build-design.md
# stderr:
# [cw-build:finish] FAILED:
#   - Headless auto-finish blocked for slice "demo-slice": Needs Attention is not zero. Keep status "verified" and escalate to human decision:
#     - test/other_module.test.mts modified assertions outside declared scope.
```

| 参数 / 环境变量 | 作用 | 默认值 |
| --- | --- | --- |
| `<build_design_path>` | 待完结的 `build-design.md` 路径（必填位置参数） | 无 |
| `--headless` | 开启无头完结保护：仅当 `Needs Attention` 为 0 且 `gaps == 0` 时允许落盘 `completed`，否则拒绝并返回 `exit 1` | `false`（除非 `CW_HEADLESS` 已启用） |
| `CW_HEADLESS=1`（或 `true`） | 外循环进程级无头信号；只要任一（`--headless` 或 `CW_HEADLESS`）启用即强制激活无头拦截，防止模型漏传参数绕过安全边界 | 未设置（交互模式） |
| `--export-doc` | 额外导出 `docs/designs/<slice-id>.md` | `false` |

```text
# 4. 无头协作触发约定（由外循环在提示词中声明，如 HEADLESS / HEADLESS MODE / HEADLESS OVERRIDE）
- /cw-design（无头）：起草 -> validate_draft.mjs -> 单次对抗审阅与分诊 -> 若有建议 Accept 的 🔴 Blocker 则最多原地修订 1 轮并重跑 validate_draft.mjs -> 输出摘要与剩余 Tradeoff 后立即退出（绝不批准/锁定）。
- /cw-build（无头）：实现 -> 前置确定性审计 -> 独立 Verifier 分诊 -> verify_build_design.mjs -> 若 Needs Attention == 0 且 gaps == 0 则自动执行 finish_build.mjs --headless 后退出；否则拒绝完结、置顶输出异常清单并立即退出。
```

</details>

## 核心业务逻辑

<details>
<summary>Unchanged from Approved Design</summary>

### 核心规则

| 编号 | 规则 | 核心要求 |
| --- | --- | --- |
| `[D1]` | 影响范围路径格式强校验 | `validate_draft.mjs` 要求 `### Blast Radius` / `### 影响范围` 要么仅使用绿地豁免语句（`None — ...` / `无 — ...`），要么仅由合法分组标题与无序列表路径项组成（拒绝混入非列表文本、编号列表或代码块）；每条路径项必须以单个反引号包裹的仓库相对 POSIX 路径开头（含 `/`、文件后缀或常见根目录无后缀文件名如 `Makefile`/`Dockerfile`，禁止空格、反斜杠、`./` 前缀、绝对路径及 `..` 越界段）。 |
| `[D2]` | 无头设计单轮 Blocker 消化 | 无头设计模式下完成单次对抗审阅与分诊后，仅当分诊表中存在被明确建议 `Accept` 的 `🔴 Blocker` 时，原地修订 `design.md` 消化这些 `🔴 Blocker` 并重新通过 `validate_draft.mjs`；全流程最多自动修订 **1 轮**，绝不重跑对抗审阅，也绝不自动消化 `🟡 Tradeoff` 或 `Reject` 项。 |
| `[D3]` | 无头设计绝不自动批准 | 无头设计模式在校验通过（及至多 1 轮 Blocker 消化）后必须立即输出摘要与剩余取舍清单并干净退出；绝不阻塞等待终端确认，也绝不写入 `trace.json` 或调用 `validate_design_trace.mjs` / `approve_design.mjs`。 |
| `[D4]` | 无头构建零关注自动完结 | 无头构建模式下，仅当全部硬门禁通过、`coverage.gaps == 0` 且独立 Verifier 在 `build-design.md` 顶部明确声明零关注项（`0 items need attention` / `0 项需人工关注`）时，Builder 自动调用 `finish_build.mjs <build-design.md> --headless` 落盘 `status: "completed"` 并触发非阻断收尾钩子后退出。 |
| `[D5]` | 无头构建存在关注项拒绝完结 | 无头构建模式下，只要存在任何「需人工关注」项（或 `gaps > 0`），Builder 必须拒绝自动完结，且 `finish_build.mjs` 在 `--headless` 或 `CW_HEADLESS=1`/`true` 任一启用时于脚本层执行保守拦截（`exit 1`、不改动 `.cw/state.json` 的 `verified` 状态），将异常明细置顶透传给外循环交由人类拍板。 |

### 业务边界情况

| 场景 / 条件 | 预期行为 |
| --- | --- |
| `[EC1]` 影响范围同时写了绿地豁免语句（`None — ...` / `无 — ...`）与文件路径条目，或只写了分组标题（如 `- 🟡 **修改**`）却无任何路径子项 | `validate_draft.mjs` 直接报错拒绝，要求二选一（纯绿地豁免，或至少提供一条合法的反引号路径条目），防止外循环误判为空集合而降级串行。 |
| `[EC2]` 无头设计对抗审阅结果全部为 `🟡 Tradeoff`，或仅有被分诊为 `Reject` 的 `🔴 Blocker` | 自动修订轮数为 `0`，不修改 `design.md`，直接输出包含完整分诊表的最终摘要并立即退出，将所有 `Tradeoff` 与分诊结论留给外循环人类审批。 |
| `[EC3]` 无头设计在第 1 轮自动消化 `🔴 Blocker` 时不慎引入 Markdown 语法或路径格式问题 | 允许原地修复格式错误直至 `validate_draft.mjs` 返回 `exit 0`，但仍视为同一轮消化，绝不再次调用对抗审阅器，也不进入第 2 轮逻辑修订。 |
| `[EC4]` 无头构建的 `build-design.md` 首行写了 `0 项需人工关注`（或带 `✅`/`🟢` 前缀），但同节下方混入非良性告警/未决项，或 `.cw/state.json` 中 `coverage.gaps > 0` | `finish_build.mjs`（无头保护启用时）保守判定为「非零关注」，拒绝落盘 `completed` 并返回 `exit 1`，在 `stderr` 打印具体拦截原因；若下方仅为明确标注 `Benign`/`良性` 的分诊摘要或良性表格，则正常放行。 |
| `[EC5]` 交互模式（未传 `--headless` 且未设置 `CW_HEADLESS=1`/`true`）下存在 `Needs Attention` 项，人类审查后明确批准执行 `Finish` | `finish_build.mjs` 保持现有交互行为正常落盘 `completed`，不因无头门禁阻断人类显式拍板。 |

</details>

## 前提与关键取舍

<details>
<summary>Unchanged from Approved Design</summary>

### 假设

| 默认假设 | 备选方案 | 若判断错误的影响 |
| --- | --- | --- |
| `[T1]` 外循环通过提示词中的无头指令（如 `HEADLESS` / `HEADLESS MODE` / `HEADLESS OVERRIDE`）激活协议行为，并可在构建子进程中设置 `CW_HEADLESS=1` 锁定脚本层保护。 | 仅依赖提示词约束而不支持进程级环境变量。 | 若外循环仅传提示词未设 `CW_HEADLESS=1`，仍由 `--headless` 与 `SKILL.md` 约束；设置 `CW_HEADLESS=1` 后即使模型漏传 `--headless` 或重试去掉参数也无法绕过脚本层拦截。 |
| `[T2]` `finish_build.mjs --headless` 通过解析 `build-design.md` 顶部 `## Needs Attention` / `## 需人工关注` 区块（搭配 `state.json` 中的 `coverage.gaps`）判定是否为零关注，不在 `.cw/state.json` 新增 `needs_attention_count` 冗余字段。 | 在 `verify_build_design.mjs` 新增 `--needs-attention <N>` 参数并持久化进 `.cw/state.json`。 | 若 Verifier 使用非标准零关注措辞（未包含 `0 items need attention` / `0 项需人工关注`），保守拦截会将其当作非零关注并暴露给人工审查，不会误放行高风险异常。 |

### 不可逆取舍

| 决策点 | 选择方案 | 备选方案 | 理由与代价 |
| --- | --- | --- | --- |
| `[T3]` `### Blast Radius` / `### 影响范围` 路径条目强校验契约 | 在 `validate_draft.mjs` 强制每条非分组文件项以单个反引号仓库相对 POSIX 路径开头，拒绝裸路径、纯描述与 `./` / `..` / `\` / 绝对路径。 | 仅在 `SKILL.md` 软性提示格式，由外循环或 `check_blast_radius.mjs` 自行容错解析。 | 在设计校验源头杜绝外循环解析降级，与 `check_blast_radius.mts` 保持单一契约；代价是旧草稿若写了不带反引号的路径或 `./` 前缀，重新校验时需按报错行号补齐反引号。 |
| `[T4]` 无头构建完结安全边界的双重防线 | 同时在 `skills/cw-build/SKILL.md` 规定无头协议，并在 `finish_build.mjs` 通过 `--headless` 或环境变量 `CW_HEADLESS=1`/`true` 启用脚本层确定性拦截（非零关注或 `gaps > 0` 直接 `exit 1`）。 | 仅靠 `SKILL.md` 提示词约束 Agent 不要调用 `finish_build.mjs`，或仅靠可被模型省略的 CLI 参数。 | 只要外循环在子进程注入 `CW_HEADLESS=1`，即使模型误判或漏传 `--headless`，脚本层仍会确定性拒绝落盘 `completed`，守住外循环安全底线；代价是增加公开参数 `--headless` 与环境变量 `CW_HEADLESS`。 |

</details>

## 架构与数据

<details>
<summary>Unchanged from Approved Design</summary>

```ts
// --- src/cw-design/validator.mts ---

// Responsibility: 校验单个影响范围路径标记是否为合法的仓库相对 POSIX 路径（支持文件、目录前缀与通配符）
// Input: rawPath: string — e.g., "src/cw-design/validator.mts" 或 "../outside.ts"
// Output: string | null — null 表示合法；非空字符串为具体违规原因，e.g., "must not contain parent traversal (..)"
export function validateBlastRadiusPathToken(rawPath: string): string | null;

// Responsibility: 校验设计稿全文结构、占位符、Mermaid 语法以及 ### Blast Radius / ### 影响范围 路径格式规范
// Input: content: string, draftPath: string — e.g., design.md 全文与 ".cw/slices/demo-slice/design.md"
// Output: ValidationResult — e.g., { ok: false, issues: [{ line: 88, message: "Blast Radius entry must start with a backtick-wrapped repo-relative POSIX path..." }] }
export function validateDraft(content: string, draftPath: string): ValidationResult;

// --- src/cw-build/finish_build.mts ---

// Responsibility: 表示 finishBuild 的调用选项，新增 headless 开关以在脚本层强制执行零关注自动完结边界
export interface FinishBuildOptions {
  buildDesignPath: string;
  exportDoc?: boolean;
  headless?: boolean;
  hookTimeoutMs?: number;
}

// Responsibility: 保守判定 build-design.md 顶部 Needs Attention 区块是否明确为零关注项
// Input: buildDesignMarkdown: string — e.g., 包含 "## 需人工关注\n\n0 项需人工关注 — 所有硬门禁通过，可直接 Finish。" 的 Markdown 全文
// Output: { isZero: boolean; summary: string } — e.g., { isZero: true, summary: "0 项需人工关注 — 所有硬门禁通过，可直接 Finish。" }
export function inspectNeedsAttentionSection(buildDesignMarkdown: string): {
  isZero: boolean;
  summary: string;
};

// Responsibility: 校验构建状态与竣工文档，在 headless 模式下额外拦截非零关注项或覆盖缺口，通过后落盘 completed 并运行收尾钩子
// Input: FinishBuildOptions — e.g., { buildDesignPath: ".cw/slices/demo-slice/build-design.md", headless: true }
// Output: FinishBuildResult — e.g., { slice_id: "demo-slice", status: "completed", completed_at: "2026-12-29T08:30:00.000Z", post_finish_hooks: [] }（或抛错保持 verified）
export function finishBuild(options: FinishBuildOptions): FinishBuildResult;
```

```mermaid
flowchart TD
  DStart["cw-design 无头模式启动"] --> DDraft["起草 design.md 并通过 validate_draft.mjs (含路径格式强校验)"]
  DDraft --> DRev["单次对抗审阅 + 主 Agent 分诊"]
  DRev --> DCheck{"是否存在建议 Accept 的 🔴 Blocker?"}
  DCheck -->|"是 (最多 1 轮)"| DFix["仅消化已采纳 🔴 Blocker 并重跑 validate_draft.mjs"]
  DCheck -->|"否 (0 轮)"| DOut["输出摘要 + 剩余 Tradeoff 并立即退出 (绝不批准)"]
  DFix --> DOut

  BStart["cw-build 无头模式启动"] --> BVerify["前置确定性审计 -> 独立 Verifier 分诊 -> verify_build_design.mjs"]
  BVerify --> BCheck{"Needs Attention == 0 且 gaps == 0?"}
  BCheck -->|"是"| BFinish["自动执行 finish_build.mjs --headless 落盘 completed + 收尾钩子"]
  BFinish --> BExitOk["输出完成摘要并立即退出"]
  BCheck -->|"否"| BBlock["拒绝自动完结 (保持 verified, --headless 亦确定性 exit 1)"]
  BBlock --> BExitEsc["置顶暴露 Needs Attention 清单并退出等待人工介入"]
```

</details>
