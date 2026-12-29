# 04: 面向外循环的无头协作协议

## 目标与范围

让 `cw-design` 与 `cw-build` 原生支持外循环编排器（如 `cw-loop`）的无头驱动模式，并收紧设计阶段的影响范围路径格式校验。设计阶段在校验通过后，无头模式下仅对对抗审阅明确建议采纳的 `🔴 Blocker` 最多自动原地消化 1 轮并干净退出（绝不自动批准）；构建阶段在无头模式下仅当「需人工关注」为 0 且所有硬门禁通过时自动完结落盘，存在任何需关注项时拒绝自动完结并暴露给外循环由人类拍板。

<details>
<summary>Extracted Requirements (R1..Rn)</summary>

- **R1**: 设计校验（`validate_draft.mjs`）强制校验 `### Blast Radius` / `### 影响范围` 中的路径条目格式规范（反引号包裹的仓库相对 POSIX 路径，或合法绿地豁免语句），确保外循环并发分波与影响范围门禁稳定解析而不误降级。
- **R2**: 无头设计模式下，遇到对抗审阅明确建议采纳（`Accept`）的 `🔴 Blocker` 时，最多自动原地修订 1 轮并重新通过设计校验后即干净退出；保留所有 `🟡 Tradeoff` 与未采纳项交由外循环人工审批，绝不等待终端交互，也绝不自动生成 `trace.json` 或执行批准锁定脚本。
- **R3**: 无头构建模式下，当所有硬门禁通过、`gaps == 0` 且独立 Verifier 判定「需人工关注」为 0 时，自动调用完结门禁完成切片收尾、落盘 `status: "completed"` 并触发非阻断收尾钩子后干净退出。
- **R4**: 无头构建模式下，只要存在任何「需人工关注」项（或 `gaps > 0`），协议与确定性门禁均拒绝自动完结，保持状态为 `verified` 并将异常项置顶暴露给外循环等待人工介入。

</details>

<details>
<summary>Agent Guardrails: Out of Scope / Non-Goals (Not Required for Human Review)</summary>

- 不修改交互模式下人类对设计审批（`Approve` / `Explain` / `Revise`）与构建收尾（`Walkthrough` / `Refine` / `Finish`）的最终决策权。
- 不实现外循环编排器（`cw-loop`）本身的调度、并发分波或冲突解决逻辑。
- 不修改 `build-design.md` 文件名，不改动 `check_blast_radius.mjs` 的测试文件软警告规则（已由 `cw080-01` 完成）或 `post_finish.hooks` / `test_commands` 门禁（已由 `cw080-03` 完成）。
- 不新增用于绕过无头安全边界的跳过开关（例如 `--force-finish` 或跳过路径校验开关）。

</details>

## 用法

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

## 核心业务逻辑

> 注意：以下是不可妥协的核心业务规则与边界约定，如有异议请在此直接提出。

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

<details>
<summary>Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist (Not Required for Human Review)</summary>

- [ ] `validator.mts` 单元测试覆盖有效路径格式：精确文件（`` `src/cw-design/validator.mts` ``）、根目录文件（`` `package.json` ``、`` `Dockerfile` ``、`` `Makefile` ``、`` `LICENSE` ``）、目录前缀（`` `src/cw-design/` ``）、通配符（`` `test/cw-design/*.test.mts` ``）、行尾描述含行内代码符号（`` - `src/gateway/middleware.ts` — invokes `checkQuota` ``）、中英文分组标题（`- 🟢 **Added**` / `- 🟡 **修改**` / `- **Touch / Modify**`）以及绿地豁免（`None — ...` / `无 — ...`）。
- [ ] `validator.mts` 单元测试覆盖拒绝场景：无反引号裸路径（`- src/foo.ts`）、漏写 `- ` 的裸路径行、编号列表（`1. \`src/foo.ts\``）、`### Blast Radius` 内嵌围栏代码块、纯中文/英文描述无路径（`- 修改核心校验`）、单反引号内含空格或多路径（`` `src/a.ts, src/b.ts` ``）、绝对路径（`` `/etc/hosts` ``、`C:/foo.ts`）、`./` 前缀（`` `./src/foo.ts` ``）、Windows 反斜杠（`` `src\foo.ts` ``）、父目录穿越（`` `../foo.ts` ``、`` `src/../foo.ts` ``）、无 `/` 且非已知根目录无后缀文件的裸词（`` `validator` ``）、空分组无任何路径、绿地豁免与路径列表混写。
- [ ] `check_blast_radius.mts` 同步支持常见根目录无后缀文件名（如 `Dockerfile`、`Makefile`、`LICENSE`），确保设计与构建影响范围解析一致。
- [ ] `finish_build.mts` 单元测试与 CLI 验收测试覆盖 `--headless` 与 `CW_HEADLESS=1`/`true`：中英文零关注声明（含可选 `✅`/`🟢` 前缀、良性分诊列表或全良性表格）且 `gaps === 0` 时返回 `exit 0` 并落盘 `completed`；非零关注文案、模糊文案、同节混入 `⚠️`/`🔴`/非良性列表或表格行、`gaps > 0` 时均返回 `exit 1` 且 `.cw/state.json` 保持 `status: "verified"`；仅设 `CW_HEADLESS=1` 未传 `--headless` 时同样强制拦截；非无头模式在存在 `Needs Attention` 时仍正常完结。
- [ ] `test/cw-design/skill_contract.test.mts` 与 `test/cw-build/finish_build.test.mts` 扩展契约测试，断言 `skills/cw-design/SKILL.md`、`skills/cw-design/assets/design-draft.md`、`skills/cw-build/SKILL.md` 包含完整的无头协作协议锚点。
- [ ] 编译产出 `skills/cw-design/scripts/validator.mjs` 与 `skills/cw-build/scripts/finish_build.mjs` 保持零外部依赖，全量通过 `npm run check`。

</details>

## 前提与关键取舍

> 注意：请先确认以下默认假设与不可逆选择，如有异议请在阅读架构前提出。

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

## 架构与数据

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

### 影响范围

- 🟡 **修改**
  - `src/cw-design/validator.mts` — 新增 `validateBlastRadiusPathToken` 与 `### Blast Radius` / `### 影响范围` 路径格式强校验逻辑（含拒绝非列表/代码块与常见根目录无后缀文件白名单）。
  - `src/cw-build/check_blast_radius.mts` — 同步支持常见根目录无后缀文件名（如 `Dockerfile`、`Makefile`、`LICENSE`），与 `validator.mts` 保持一致。
  - `src/cw-build/finish_build.mts` — 新增 `--headless` 参数与 `CW_HEADLESS` 环境变量支持、`inspectNeedsAttentionSection` 零关注保守校验与非零关注拦截逻辑。
  - `skills/cw-design/SKILL.md` — 补充影响范围反引号路径规范与 `cw-design` 无头协作协议（单轮已采纳 `🔴 Blocker` 自动消化、保留 `🟡 Tradeoff`、绝不自动批准、立即退出）。
  - `skills/cw-design/assets/design-draft.md` — 将 `### Blast Radius` 模板示例更新为反引号包裹路径格式。
  - `skills/cw-build/SKILL.md` — 补充 `cw-build` 无头协作协议（零关注自动调用 `finish_build.mjs --headless` 完结；存在关注项拒绝完结并置顶暴露异常后立即退出）。
  - `skills/cw-design/scripts/validator.mjs` — 由 `npm run build:cw-design` 同步编译生成。
  - `skills/cw-build/scripts/check_blast_radius.mjs` — 由 `npm run build:cw-build` 同步编译生成。
  - `skills/cw-build/scripts/finish_build.mjs` — 由 `npm run build:cw-build` 同步编译生成。
  - `test/cw-design/validator.test.mts` — 新增影响范围路径格式校验的正反例单元测试与 CLI 验收测试。
  - `test/cw-design/skill_contract.test.mts` — 扩展契约测试覆盖 `cw-design` 无头协议与模板反引号路径要求。
  - `test/cw-build/check_blast_radius.test.mts` — 补充常见根目录无后缀文件解析单测。
  - `test/cw-build/finish_build.test.mts` — 新增 `finish_build.mjs` `--headless` / `CW_HEADLESS` 零关注放行、非零关注/`gaps > 0` 拦截、交互模式不受影响测试及 `cw-build` 无头协议契约断言。

<details>
<summary>Agent Guardrails: Mechanical Details & File Layouts (Not Required for Human Review)</summary>

```text
1. src/cw-design/validator.mts — Blast Radius 校验细则：
   - 定位 `### Blast Radius` / `### 影响范围` 后，扫描至下一个 `##`/`###` 或 `<details`（仅跳过空行与引用行 `>`）。
   - 围栏代码块（``` / ~~~）若出现在 `### Blast Radius` 节内直接报错（路径条目不得藏在代码块中）。
   - 分组标题行识别：
     - 匹配 `/^[-*+]\s+(?:[🟢🟡🔴]\s*)?\*\*[^*]+\*\*(?:\s*[（(][^）)]*[）)])?\s*$/`
     - 允许出现（不要求携带路径），但整个章节不能只有分组标题而没有任何文件条目。
   - 绿地豁免行识别：`ESCAPE_HATCH_RE`（`/^(?:None|无)\s*[—–-]\s*\S+/`）。
     - 若出现绿地豁免行且无任何其他内容行 -> 通过。
     - 若同时出现绿地豁免行与其他内容行 -> 在对应行报错（不可混用）。
   - 其他任意非空非引用行：
     - 若不是无序列表项（不匹配 `/^\s*[-*+]\s+/`，如编号列表 `1. ...` 或漏写 `- ` 的裸路径行）-> 直接在对应行报错。
     - 无序列表项必须以反引号路径开头：`/^\s*[-*+]\s+`([^`\r\n]+)`/`；否则报错（提示 `- \`src/module/file.ts\` — reason`）。
     - 提取首位反引号内容交给 `validateBlastRadiusPathToken(rawPath)`：
       - 非空且不含空白字符（`/\s/`）
       - 不含反斜杠 `\`
       - 不以 `/` 开头，不匹配 Windows 盘符 `/^[A-Za-z]:/`
       - 不以 `./` 开头
       - 按 `/` 切分后不包含 `..` 段（防止路径穿越）
       - 必须包含 `/`、或具备文件扩展名（`/\.[A-Za-z0-9]+$/`）、或命中常见根目录无后缀文件名白名单（`Dockerfile`、`Makefile`、`LICENSE`、`Procfile`、`Gemfile`、`Rakefile`、`Justfile`、`Brewfile`、`Vagrantfile`、`CODEOWNERS`、`README`、`CHANGELOG`、`NOTICE`，与 `check_blast_radius.mts` 保持一致）
   - 若章节既无绿地豁免行，又无任何合法文件条目（例如仅有一行分组标题 `- 🟡 **修改**`）-> 在 `### Blast Radius` 标题行报错。

2. src/cw-build/finish_build.mts — `--headless` / `CW_HEADLESS` 保守校验细则：
   - CLI `parseArgs` 新增 `headless: { type: "boolean", default: false }`，Usage 更新为：
     `Usage: node finish_build.mjs <build_design_path> [--export-doc] [--headless]`
   - 生效条件：`const isHeadless = options.headless === true || isHeadlessEnvEnabled(process.env.CW_HEADLESS)`（识别 `"1"` / `"true"`，大小写不敏感）。
   - 当 `isHeadless` 为真时，在写入 `status = "completed"` 之前依次检查：
     a) `slice.build?.coverage?.gaps` 必须严格等于 `0`（非 0 或缺失时抛错拦截）。
     b) 调用 `inspectNeedsAttentionSection(text)`：
        - 提取首个 `## Needs Attention` / `## 需人工关注` 节内、排除围栏代码块后的非空非引用行。
        - 首行剥离可选前导列表符（`- ` / `* `）、可选状态图标（`✅` / `🟢`）及首尾 `**` / `*` 后，必须匹配 `/^0\s*(?:items?\s+need\s+attention|项需人工关注)(?:\b|[—–\-\s，,。.!！]|$)/i`。
        - 后续行按白名单保守判定（仅允许良性分诊/软信号零项汇总）：
          - 任意后续行若含 `⚠️` / `🔴` / `❌` 或非零关注计数（`/[1-9]\d*\s*(?:items?\s+need\s+attention|项需人工关注)/i`）-> 判定 `isZero: false`。
          - 若后续行包含 Markdown 表格数据行（排除表头与分隔行 `| --- |`），每条数据行均须显式标注 `Benign` 或 `良性`，否则判定 `isZero: false`。
          - 若后续行包含普通列表项或正文行，须明确属于良性/零软信号摘要（含 `Benign` / `良性` / `确定性审计软信号` / `soft signal` / `0 项` / `0 items`），否则保守判定 `isZero: false`，防止首行误写零关注而下方用普通列表罗列未决异常。
     c) 若 `!isZero`，抛错并在错误信息中包含 `Needs Attention` 摘要与提示 `Keep status "verified" and escalate to human decision`，进程返回 `exit 1`，`.cw/state.json` 保持 `verified` 不变。

3. skills/cw-design/SKILL.md 与 skills/cw-build/SKILL.md 契约锚点：
   - `skills/cw-design/SKILL.md` 新增 `## 6. Headless Mode Protocol (Outer-Loop Integration)`：
     - 明确触发条件（提示词显式启用 `HEADLESS` / `HEADLESS MODE` / `HEADLESS OVERRIDE`）、与交互模式的隔离边界。
     - 明确单轮自动消化规则：仅消化分诊表中明确建议 `Accept` 的 `🔴 Blocker`，最多 **1 轮**，重新通过 `validate_draft.mjs` 后立即退出；保留 `🟡 Tradeoff` 与 `Reject` 项交由外循环人工审批；绝不生成 `trace.json`、绝不调用 `validate_design_trace.mjs` 或 `approve_design.mjs`。
   - `skills/cw-build/SKILL.md` 新增 `## 6. Headless Mode Protocol (Outer-Loop Integration)`：
     - 明确零关注自动完结路径：`Needs Attention == 0` 且 `gaps == 0` 且硬门禁全过 -> 自动运行 `finish_build.mjs .cw/slices/<slice-id>/build-design.md --headless` 落盘 `completed` 后立即退出。
     - 明确异常拦截路径：任意 `Needs Attention > 0` 或 `gaps > 0` -> 拒绝自动完结（保持 `verified`），置顶暴露所有 `Needs Attention` 项与 `build-design.md` 链接后立即退出等待人工介入。
```

</details>
