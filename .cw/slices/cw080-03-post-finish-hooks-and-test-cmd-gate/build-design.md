# 收尾确定性钩子与测试命令落盘门禁

- **Approved Design**: `revision 1`
- **Source Commit**: `e60dcd153979fe646122e7464fe08ea8ecfa0719`

## 需人工关注

0 项需人工关注 — 所有硬门禁通过，可直接 Finish。

## 结构偏差

无 — 实现与已批准设计（revision 1）完全一致，无结构偏差。

## 验证与覆盖

本切片已通过 **三重验证（Triple-Layer Verification）**：确定性门禁与全量自动化测试（17 个测试文件、157/157 通过）+ 确定性追踪图审计（0 缺口）+ 独立 clean-context Verifier 语义复核。

- **分支覆盖率摘要（Vitest V8）**：
  - `src/cw-build/finish_build.mts`：74.4% Branch（69.59% Stmts / 86.66% Funcs；CLI 验收测试以子进程执行编译后 `.mjs`，单元测试直接覆盖超时、非法 `test_commands` 与 YAML 解析一致性）
  - `src/cw-build/verify_build_design.mts`：78.62% Branch（81.3% Stmts / 90.47% Funcs）
  - `src/cw-design/resolve_config.mts`：87.09% Branch（84.71% Stmts / 88.88% Funcs）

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
| `C6` (`src/cw-build/finish_build.mts#runPostFinishHooks`) | 3 条设计 / 2 项需求 |
| `C5` (`src/cw-build/finish_build.mts#loadPostFinishHooks`) | 2 条设计 / 1 项需求 |

### 核心规则验证（自动化测试证据）

| 规则编号 | 规则摘要 | 自动化测试证据 | 状态 |
| --- | --- | --- | --- |
| `[D1]` | 测试命令强制门禁：写入 `completed` 前校验 `test_commands` 为非空字符串数组且每条 trim 后非空，失败退出 1 且不改写 `.cw/state.json` | `AT1` (`test/cw-build/finish_build.test.mts`)、`UT4` (`test/cw-build/finish_build.test.mts`) | ✅ 通过 |
| `[D2]` | 先落盘后执行钩子：先原子写入 `completed`（及可选 `--export-doc`），再读取 `.cw/config.yaml` 中 `build.post_finish.hooks` 按序在项目根目录执行并注入 `CW_*` 环境变量 | `AT2` (`test/cw-build/finish_build.test.mts`)、`UT2` (`test/cw-build/finish_build.test.mts`)、`UT3` (`test/cw-design/resolve_config.test.mts`) | ✅ 通过 |
| `[D3]` | 钩子失败非阻断：钩子非零退出、启动失败、超时或配置损坏均不回滚 `completed`，不中断后续钩子，`stderr` 输出告警且 `stdout` JSON 记录明细，退出码保持 0 | `AT3`、`AT6`、`UT1` (`test/cw-build/finish_build.test.mts`) | ✅ 通过 |
| `[D4]` | 统一验证入口清洁：`verify_build_design.mjs` 拦截空字符串/纯空白 `--test` 并对有效命令 trim 后落盘 | `AT7`、`UT5` (`test/cw-build/verify_build_design.test.mts`) | ✅ 通过 |

### 边界情况验证（自动化测试证据）

| 边界编号 | 边界场景 | 自动化测试证据 | 状态 |
| --- | --- | --- | --- |
| `[EC1]` | 对已 `completed` 切片重跑 `finish_build.mjs`：保留原 `completed_at` 并重跑钩子；若 `HEAD` 仅包含 `.cw/` 或 `docs/designs/<slice-id>.md` 提交则放行，代码漂移仍阻断（退出 1） | `AT4` (`test/cw-build/finish_build.test.mts`) | ✅ 通过 |
| `[EC2]` | `.cw/config.yaml` 缺失或 `build.post_finish.hooks` 未配置/为空：正常完成并跳过钩子，无告警，返回 `post_finish_hooks: []` | `AT5` (`test/cw-build/finish_build.test.mts`) | ✅ 通过 |
| `[EC3]` | 第一条钩子失败或超时但第二条正常：第一条告警并记录失败后继续执行第二条，两条结果均出现在 `post_finish_hooks` 且退出码为 0 | `AT3`、`UT1` (`test/cw-build/finish_build.test.mts`) | ✅ 通过 |

### 独立 Verifier 语义复核

- ✅ **契约一致性（R1–R3 / D1–D4 / EC1–EC3 / T1–T5）**：`finishBuild` 在写盘前强制校验 `test_commands`（无跳过开关），写盘后按序执行 `.cw/config.yaml` 的 `build.post_finish.hooks` 并注入 `CW_SLICE_ID`、`CW_PROJECT_ROOT`、`CW_SOURCE_COMMIT`、`CW_BUILD_DESIGN_PATH`，单条默认 60 秒超时且失败/超时/配置损坏均不回滚 `completed`、不阻断退出码 `0`。
- ✅ **测试真实性与追踪映射**：`trace.build.tmp.json` 中全部 9 个代码锚点（`C1`–`C9`）与 12 个测试锚点（`AT1`–`AT7`、`UT1`–`UT5`）均在 `slice.diff` 中真实存在，断言严格无放水，生产代码中无追踪注释污染。
- ✅ **爆炸半径与跨 skill 解耦**：`check_blast_radius.mjs` 报告 0 个越界文件（11 个修改文件与设计影响范围完全一致）；`cw-build` 与 `cw-design` 保持各自零外部依赖的 `.cw/config.yaml` 解析实现并通过 `UT2` 验证行为完全一致。

<details>
<summary>Machine-Verified Evidence (Not Required for Human Review)</summary>

- **Gate Command**: `npm run check` (`build` + `typecheck` + `check:manifests` + `lint:ts` + `test:ts`) — EXIT 0, 17 test files, 157/157 tests passed.
- **Coverage Command**: `npm run test:coverage` (Vitest V8):
  - `src/cw-build/finish_build.mts`: 69.59% Stmts | 74.4% Branch | 86.66% Funcs | 69.59% Lines
  - `src/cw-build/verify_build_design.mts`: 81.3% Stmts | 78.62% Branch | 90.47% Funcs | 81.3% Lines
  - `src/cw-design/resolve_config.mts`: 84.71% Stmts | 87.09% Branch | 88.88% Funcs | 84.71% Lines
- **Blast Radius Gate**: `check_blast_radius.mjs` — `out_of_bounds: []`, `test_out_of_bounds: []`, 11 modified files, 0 added, 0 deleted.
- **Trace Audit Gate**: `validate_build_trace.mjs --markdown` — EXIT 0 (0 coverage gaps, 0 unlinked code nodes, 0 implementation-time design changes).
- **Verbatim Test Names**:
  - `test/cw-build/finish_build.test.mts`:
    - `blocks completion when test_commands is missing, empty, whitespace-only, or contains non-strings without mutating state.json`
    - `persists completed status first, then runs post_finish hooks in order with CW_* env vars`
    - `keeps completed status and continues remaining hooks when a hook fails (exit 0 + stderr warning)`
    - `allows re-running finish_build.mjs on a completed slice when HEAD only advanced with .cw/ or exported doc commits, but blocks code drift`
    - `locks completed status, exports docs/designs/<id>.md only with --export-doc, and is idempotent`
    - `warns without rolling back completed status when .cw/config.yaml has invalid UTF-8`
    - `throws and leaves state.json untouched when finishBuild sees missing or blank test_commands`
    - `records timeout non-blockingly and still executes subsequent hooks`
    - `matches cw-design parseCwConfigYaml output identically across complex YAML hook cases`
  - `test/cw-build/verify_build_design.test.mts`:
    - `rejects missing, empty, or whitespace-only --test values and trims valid commands`
    - `rejects empty or whitespace-only testCommands and trims valid commands in verifyBuildDesign`
  - `test/cw-design/resolve_config.test.mts`:
    - `parses build.post_finish.hooks block sequences, inline arrays, quotes, and sibling key isolation`

</details>

## 交付文件

- 🟡 **Modified**
  - `src/cw-build/finish_build.mts` — 增加 `test_commands` 强制门禁、已完成切片 `.cw/` 与导出文档 `HEAD` 漂移放行、`.cw/config.yaml` 收尾钩子解析及落盘后非阻断顺序执行逻辑
  - `src/cw-build/verify_build_design.mts` — 在 `validateVerifyOptions` 中拦截空/纯空白 `--test` 参数并在落盘前对有效命令做 trim
  - `src/cw-design/resolve_config.mts` — 在 `CwConfig` 与 `parseCwConfigYaml` 中增加 `build.post_finish.hooks` 列表解析支持（默认 `[]`）
  - `skills/cw-build/SKILL.md` — 更新 `Finish` 阶段说明，补充 `test_commands` 强制门禁与非阻断收尾钩子行为
  - `skills/cw-design/SKILL.md` — 在 `.cw/config.yaml` 配置示例中补充 `build.post_finish.hooks`
  - `skills/cw-build/scripts/finish_build.mjs` — 编译产物
  - `skills/cw-build/scripts/verify_build_design.mjs` — 编译产物
  - `skills/cw-design/scripts/resolve_config.mjs` — 编译产物
  - `test/cw-build/finish_build.test.mts` — 新增测试命令门禁、钩子顺序执行与环境变量注入、失败/超时/配置损坏非阻断、已完成切片重跑与 YAML 解析一致性测试
  - `test/cw-build/verify_build_design.test.mts` — 新增空/纯空白 `--test` 校验与 trim 单元测试及 CLI 验收测试
  - `test/cw-design/resolve_config.test.mts` — 更新默认配置断言并新增 `build.post_finish.hooks` 块级/行内列表与兄弟键隔离测试

## 目标与范围

<details>
<summary>Unchanged from Approved Design</summary>

本切片为 `cw-build` 的完成门禁（`finish_build.mjs`）补齐两项确定性能力：在锁定切片完成前，强制校验 `.cw/state.json` 中已记录非空的可重跑测试命令（默认全局规则，无配置开关）；在完成状态落盘后，按顺序自动执行 `.cw/config.yaml` 中声明的项目级收尾钩子。若某条收尾钩子执行失败或超时，门禁仅输出清晰告警而不阻断或回滚切片的完成状态。

- **R1**：切片锁定完成前，强制校验 `.cw/state.json` 中该切片已记录非空、可重跑的测试命令清单；若缺失或为空，门禁拒绝完成并给出明确修复指引（默认全局规则，不新增开关）。
- **R2**：切片锁定完成后，自动读取项目级 `.cw/config.yaml` 中配置的收尾钩子并按声明顺序执行（如刷新本地代码索引、自动提交 `.cw/` 产物），不将特定工具硬编码进 CW 核心脚本。
- **R3**：收尾钩子执行失败或超时时，输出明确告警与失败原因供后续补跑，切片本身仍保持 `completed` 状态且 `finish_build.mjs` 以退出码 `0` 结束，不卡死主流程或外循环。

</details>

## 用法

<details>
<summary>Unchanged from Approved Design</summary>

在项目根目录的 `.cw/config.yaml` 中声明通用收尾钩子：

```yaml
design:
  adversarial_review:
    command: ""
build:
  verifier:
    command: ""
  post_finish:
    hooks:
      - "codegraph index"
      - "git add .cw/ && git commit -m \"chore(cw): finish $CW_SLICE_ID\""
```

**正常路径（测试命令已落盘 + 收尾钩子全部成功）**：

```text
$ node skills/cw-build/scripts/finish_build.mjs .cw/slices/rate-limiter/build-design.md
{
  "slice_id": "rate-limiter",
  "status": "completed",
  "completed_at": "2026-12-29T08:00:00.000Z",
  "post_finish_hooks": [
    { "command": "codegraph index", "ok": true, "exit_code": 0 },
    { "command": "git add .cw/ && git commit -m \"chore(cw): finish $CW_SLICE_ID\"", "ok": true, "exit_code": 0 }
  ]
}
```

**失败路径 1（硬阻断：未记录可重跑测试命令，退出码 `1`）**：

```text
$ node skills/cw-build/scripts/finish_build.mjs .cw/slices/rate-limiter/build-design.md
[cw-build:finish] FAILED:
  - Slice "rate-limiter" has no runnable test_commands recorded in .cw/state.json.
  - Re-run verify_build_design.mjs with at least one non-empty --test "<command>" before finishing.
```

**失败路径 2（非阻断告警：某条收尾钩子失败，切片仍完成，退出码 `0`）**：

```text
$ node skills/cw-build/scripts/finish_build.mjs .cw/slices/rate-limiter/build-design.md
# stderr:
[cw-build:finish] WARNING: post-finish hook #1 failed (exit 127): codegraph index — sh: codegraph: command not found
# stdout:
{
  "slice_id": "rate-limiter",
  "status": "completed",
  "completed_at": "2026-12-29T08:00:00.000Z",
  "post_finish_hooks": [
    { "command": "codegraph index", "ok": false, "exit_code": 127, "error": "sh: codegraph: command not found" }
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
| `[D1]` | 测试命令强制门禁 | `finish_build.mjs` 在写入 `status: "completed"` 前，必须校验 `slice.build.test_commands` 为非空字符串数组且每条命令去除首尾空白后非空；不满足时拒绝完成（退出码 `1`），不修改 `.cw/state.json`。该规则为全局默认，不提供跳过开关。 |
| `[D2]` | 先落盘后执行钩子 | `finish_build.mjs` 必须先将 `status: "completed"` 原子写入 `.cw/state.json`（及可选 `--export-doc` 写出），再读取 `.cw/config.yaml` 中的 `build.post_finish.hooks` 并按声明顺序在项目根目录逐条执行。 |
| `[D3]` | 钩子失败非阻断 | 任一收尾钩子返回非零退出码、启动失败或超时时，不回滚 `completed` 状态，也不中断后续钩子的执行；将失败命令、退出码与错误摘要输出到 `stderr` 告警，同时在 `stdout` JSON 的 `post_finish_hooks` 中记录明细，进程退出码保持为 `0`。 |
| `[D4]` | 统一验证入口清洁 | `verify_build_design.mjs` 在接收 `--test` 参数时同步拦截空字符串或纯空白命令，避免无效测试命令提前混入 `.cw/state.json`。 |

### 业务边界情况

| 场景 / 条件 | 预期行为 |
| --- | --- |
| `[EC1]` 对已处于 `completed` 状态的切片重复执行 `finish_build.mjs`（含首次收尾钩子已提交 `.cw/` 导致 `HEAD` 前进的场景） | 保持原有的 `completed_at` 不变，仍校验测试命令并按序重新执行 `build.post_finish.hooks`；若 `HEAD` 已相对 `source_commit` 前进，只要新增提交的变更全部位于 `.cw/`（或 `--export-doc` 导出的 `docs/designs/<slice-id>.md`）内则放行重跑，否则仍按代码漂移阻断（退出码 `1`）。 |
| `[EC2]` `.cw/config.yaml` 不存在，或 `build.post_finish.hooks` 未配置/为空 | 正常完成切片并跳过钩子执行，不输出告警，`stdout` 返回 `post_finish_hooks: []`。 |
| `[EC3]` 第一条钩子失败但第二条钩子可正常执行 | 第一条记录失败并输出 `stderr` 告警后，继续执行第二条钩子；两条结果均完整出现在 `post_finish_hooks` 中，进程仍以 `0` 退出。 |

### 安全与权限

- `.cw/config.yaml` 与仓库代码同属项目级信任边界；收尾钩子仅在当前 `projectRoot` 下以当前用户权限通过本地 shell 执行，不提权，也不自动下载或拉取远程脚本。
- 每条收尾钩子内置 60 秒默认执行超时，防止外部索引器或脚本挂死导致外循环永久阻塞。

</details>

## 前提与关键取舍

<details>
<summary>Unchanged from Approved Design</summary>

### 假设

| 假设（默认采用） | 考虑过的备选方案 | 若假设错误的影响 |
| --- | --- | --- |
| `[T1]` 收尾钩子默认应幂等，重复调用 `finish_build.mjs` 时允许重新触发 | 在 `.cw/state.json` 增加 `hooks_ran` 标记，二次调用时跳过钩子 | 若用户配置了非幂等钩子（如无条件发通知），使用 `--export-doc` 二次调用时会重复触发；但可随时改为按需标记，改造成本低。 |
| `[T2]` 单条收尾钩子 60 秒默认超时足够覆盖常规索引刷新与本地 git 提交 | 不设超时（允许无限等待），或新增 `timeout_ms` 配置项 | 超大仓库首次全量建索引若超过 60 秒会收到超时告警需手动补跑，但可避免外循环无限卡死，且遵守不引入冗余开关原则。 |

### 不可逆取舍

| 决策项 | 采用方案 | 备选方案 | 理由与代价 |
| --- | --- | --- | --- |
| `[T3]` 项目级钩子配置契约 | 在现有 `.cw/config.yaml` 下新增 `build.post_finish.hooks` 字符串列表（与 `design.adversarial_review.command`、`build.verifier.command` 同文件管理） | 新增独立的 `.cw/hooks.json` 或环境变量 `CW_POST_FINISH_HOOKS` | 复用已有项目级配置文件，减少配置文件碎片；一旦发布，该 YAML 键路径即成为对外配置契约需保持兼容。 |
| `[T4]` `finish_build.mjs` 输出契约 | 在 `stdout` JSON 根对象中新增固定字段 `post_finish_hooks: PostFinishHookResult[]`（无钩子时为 `[]`）及可选字段 `post_finish_warning?: string`（仅配置读取失败时出现），并将钩子/配置告警打印至 `stderr` | 钩子失败时返回非零退出码（如 `2`），或直接把告警混入 `stdout` | 保持 `stdout` 为纯净 JSON 且退出码 `0` 严格对齐 Spec `D5`（不阻断主流程与外循环）；外循环编排器只需解析 `stdout` JSON 即可区分“无钩子”、“配置损坏”与每条钩子成败。 |
| `[T5]` 跨 skill 零运行时耦合 | 在 `src/cw-build/finish_build.mts` 与 `src/cw-design/resolve_config.mts` 中各自保持零依赖 `.cw/config.yaml` 解析函数，并通过共享测试用例保障行为一致 | 抽取公共 `src/shared/` 模块供两个 skill 运行时相互引用 | 保持 `skills/cw-build/` 与 `skills/cw-design/` 可独立分发且零跨目录 import；代价是演进 `.cw/config.yaml` 字段时需同步维护两处解析逻辑。 |

</details>

## 架构与数据

<details>
<summary>Unchanged from Approved Design</summary>

```ts
// src/cw-build/finish_build.mts

// Responsibility: 表示单条项目级收尾钩子的执行结果，供 finish_build JSON 输出与外循环消费
export interface PostFinishHookResult {
  command: string;
  ok: boolean;
  exit_code: number | null;
  error?: string;
}

// Responsibility: 表示 finish_build 完成后输出的结构化结果（含收尾钩子执行明细与可选配置告警）
export interface FinishBuildResult {
  slice_id: string;
  status: "completed";
  completed_at: string;
  exported_doc?: string;
  post_finish_hooks: PostFinishHookResult[];
  post_finish_warning?: string;
}

// Responsibility: 读取项目 .cw/config.yaml 中的 build.post_finish.hooks 列表（不跨 skill 导入 cw-design）
// Input: 项目根目录绝对路径 — e.g., "/repo/my-app"
// Output: 按声明顺序排列的非空钩子命令数组（文件缺失时返回 []） — e.g., ["codegraph index"]
export function loadPostFinishHooks(projectRoot: string): string[];

// Responsibility: 锁定切片完成状态（含测试命令门禁），并在落盘后按序执行非阻断收尾钩子
// Input: 完成选项（build-design.md 路径、是否导出文档、可选单条钩子超时毫秒数） — e.g., { buildDesignPath: "/repo/.cw/slices/rate-limiter/build-design.md", exportDoc: false }
// Output: 包含 completed_at 与 post_finish_hooks 明细的 FinishBuildResult，或前置门禁失败时抛出 Error — e.g., { slice_id: "rate-limiter", status: "completed", completed_at: "2026-12-29T08:00:00.000Z", post_finish_hooks: [] }
export function finishBuild(options: FinishBuildOptions): FinishBuildResult;

// src/cw-design/resolve_config.mts

// Responsibility: 扩展项目级 CW 配置模型，使 resolve_config.mjs 同步识别 build.post_finish.hooks
export interface CwConfig {
  design: { adversarial_review: { command: string } };
  build: {
    verifier: { command: string };
    post_finish: { hooks: string[] };
  };
}
```

```mermaid
flowchart LR
  Start["finish_build.mjs"] --> PreGate{"前置门禁\n(status / HEAD / test_commands 非空)"}
  PreGate -- "不通过" --> Fail["stderr 报错\nexit 1 (不改 state.json)"]
  PreGate -- "通过" --> Lock["原子写入 completed\n+ 可选 --export-doc"]
  Lock --> LoadCfg{"读取 .cw/config.yaml\nbuild.post_finish.hooks"}
  LoadCfg -- "读取异常" --> CfgWarn["stderr 告警\npost_finish_hooks = []"]
  LoadCfg -- "0 条钩子" --> Done["stdout JSON\nexit 0"]
  LoadCfg -- "1..N 条钩子" --> Loop["按序执行每条钩子\n(cwd=projectRoot, 60s timeout)"]
  Loop --> HookRes{"退出码 == 0?"}
  HookRes -- "是" --> Next["记录 ok: true\n继续下一条"]
  HookRes -- "否 / 超时" --> Warn["stderr 告警 + 记录 ok: false\n继续下一条"]
  Next --> Done
  Warn --> Done
  CfgWarn --> Done
```

</details>
