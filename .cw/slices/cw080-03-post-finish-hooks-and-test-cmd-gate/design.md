# 收尾确定性钩子与测试命令落盘门禁

## 目标与范围

本切片为 `cw-build` 的完成门禁（`finish_build.mjs`）补齐两项确定性能力：在锁定切片完成前，强制校验 `.cw/state.json` 中已记录非空的可重跑测试命令（默认全局规则，无配置开关）；在完成状态落盘后，按顺序自动执行 `.cw/config.yaml` 中声明的项目级收尾钩子。若某条收尾钩子执行失败或超时，门禁仅输出清晰告警而不阻断或回滚切片的完成状态。

<details>
<summary>Extracted Requirements (R1..Rn)</summary>

- **R1**：切片锁定完成前，强制校验 `.cw/state.json` 中该切片已记录非空、可重跑的测试命令清单；若缺失或为空，门禁拒绝完成并给出明确修复指引（默认全局规则，不新增开关）。
- **R2**：切片锁定完成后，自动读取项目级 `.cw/config.yaml` 中配置的收尾钩子并按声明顺序执行（如刷新本地代码索引、自动提交 `.cw/` 产物），不将特定工具硬编码进 CW 核心脚本。
- **R3**：收尾钩子执行失败或超时时，输出明确告警与失败原因供后续补跑，切片本身仍保持 `completed` 状态且 `finish_build.mjs` 以退出码 `0` 结束，不卡死主流程或外循环。

</details>

<details>
<summary>Agent Guardrails: Out of Scope / Non-Goals (Not Required for Human Review)</summary>

- 不将 `codegraph`、`lean-ctx` 等特定个人工具硬编码进 CW 核心脚本，仅提供通用项目级 `build.post_finish.hooks` 机制。
- 不新增“是否强制校验测试命令”的配置开关或 CLI 跳过参数。
- 不实现无头构建自动完结逻辑（属于 `cw080-04-headless-outer-loop-protocol`）。
- 不修改 `build-design.md` 文件名与正文结构。

</details>

## 用法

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

## 核心业务逻辑

> 注意：下方为不可妥协的核心业务规则与边界约定，如有异议请在此处直接提出。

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

<details>
<summary>Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist (Not Required for Human Review)</summary>

- [ ] `slice.build` 缺失、`test_commands` 为 `undefined`/空数组/包含非字符串元素或纯空白字符串（如 `["   "]`）时，`finish_build.mjs` 均拒绝完成（退出码 `1`）且不改写 `.cw/state.json`。
- [ ] `verify_build_design.mjs` 收到 `--test ""` 或 `--test "   "` 时直接失败退出（退出码 `1`），提示提供非空测试命令；有效命令自动 trim 后落盘。
- [ ] `.cw/config.yaml` 存在但内容为非法 UTF-8 或无法读取时，因完成状态已落盘，不回滚 `completed`，向 `stderr` 输出清晰配置告警，并在 `stdout` JSON 中返回 `post_finish_warning` 与 `post_finish_hooks: []`，以退出码 `0` 结束。
- [ ] YAML 列表解析同时支持块级序列（`- "..."`）与行内数组（`hooks: []`、`hooks: ["cmd1", "cmd2"]`），支持单/双引号转义（`\"`、`\\`）、内部 `#`/`:`/空格与行尾注释；遇任意非 `- ` 键值行立即退出序列，不把兄弟键（如未来新增的 `post_finish.other_list`）误解析为钩子。
- [ ] 单元测试覆盖 `cw-build` 与 `cw-design` 两份 `.cw/config.yaml` 解析逻辑对同一组复杂用例（含引号转义、行内数组、兄弟键隔离）产出完全一致的结果。
- [ ] 执行钩子时注入只读上下文环境变量：`CW_SLICE_ID`、`CW_PROJECT_ROOT`、`CW_SOURCE_COMMIT`、`CW_BUILD_DESIGN_PATH`，便于通用命令（如自动提交 `.cw/`）引用当前切片信息。
- [ ] 钩子超过 60 秒超时（测试中可通过内部参数或短命令覆盖超时路径）时，记录 `ok: false`、`exit_code: null` 及明确超时错误信息到 `stderr` 与 JSON 输出，不阻断后续钩子与退出码 `0`。
- [ ] 编译后的 `skills/cw-build/scripts/*.mjs` 与 `skills/cw-design/scripts/*.mjs` 保持零外部依赖，且 `cw-build` 与 `cw-design` 之间不引入跨 skill 运行时 import。

</details>

## 前提与关键取舍

> 注意：请先确认以下默认假设与不可逆取舍；如有不同意见，请先提出再阅读架构部分。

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

## 架构与数据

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

### 影响范围

- 🟡 **修改**
  - `src/cw-build/finish_build.mts` — 增加 `test_commands` 强制校验、`.cw/config.yaml` 收尾钩子解析及落盘后的非阻断顺序执行逻辑
  - `src/cw-build/verify_build_design.mts` — 在 `validateVerifyOptions` 中拦截空字符串/纯空白 `--test` 参数并对有效命令做 trim
  - `src/cw-design/resolve_config.mts` — 在 `CwConfig` 与 `parseCwConfigYaml` 中增加 `build.post_finish.hooks` 列表解析支持（默认 `[]`）
  - `skills/cw-build/SKILL.md` — 更新第 5 节 `Finish` 说明，补充测试命令落盘门禁与 `.cw/config.yaml` 收尾钩子非阻断行为
  - `skills/cw-design/SKILL.md` — 在第 4 节 `.cw/config.yaml` 配置示例中补充 `build.post_finish.hooks` 字段
  - `skills/cw-build/scripts/finish_build.mjs` — `npm run build` 编译产物
  - `skills/cw-build/scripts/verify_build_design.mjs` — `npm run build` 编译产物
  - `skills/cw-design/scripts/resolve_config.mjs` — `npm run build` 编译产物
  - `test/cw-build/finish_build.test.mts` — 新增测试命令门禁、钩子顺序执行、环境变量注入、失败/超时非阻断及配置异常告警测试
  - `test/cw-build/verify_build_design.test.mts` — 新增空白 `--test` 参数校验测试
  - `test/cw-design/resolve_config.test.mts` — 更新默认配置断言并新增 `build.post_finish.hooks` YAML 列表解析测试

<details>
<summary>Agent Guardrails: Mechanical Details & File Layouts (Not Required for Human Review)</summary>

```text
1. test_commands 校验规则（finish_build.mts 与 verify_build_design.mts 保持一致）:
   - 合法条件：Array.isArray(cmds) && cmds.length > 0 && cmds.every(c => typeof c === "string" && c.trim().length > 0)
   - verify_build_design.mts 在落盘前将 options.testCommands 映射为 c.trim()，若原数组为空或任一条 trim 后为空则抛错退出 1。
   - finish_build.mts 在 verifyDesignIntegrity / git HEAD / build-design.md 校验之后、writeStateAtomically 之前校验 slice.build?.test_commands，失败抛错退出 1。

2. .cw/config.yaml 零依赖列表解析规则（同时存在于 src/cw-design/resolve_config.mts 与 src/cw-build/finish_build.mts，保持各 skill 独立零跨包依赖）:
   - 识别层级键路径 `build.post_finish.hooks`：
     - 块级序列：在进入 `hooks:`（值部分为空）后记录 `inHooksList = true` 与 `hooksIndent`；仅当后续非空非注释行匹配 `/^-\s+(.*)$/` 且缩进 `>= hooksIndent` 时追加为钩子项；一旦遇到任意非 `- ` 键值行（包括同级兄弟键或缩进更小的键），立即置 `inHooksList = false` 并按常规缩进栈继续解析。
     - 行内数组：当 `hooks:` 右侧为 `[...]`（如 `hooks: []` 或 `hooks: ["codegraph index", 'echo ok']`）时，按引号感知的逗号分隔解析为字符串数组（不进入块级序列）。
   - 每个列表项复用 stripInlineComment + parseScalarValue 去除引号、处理转义（`\"`、`\\`、`''`）与行尾 `# 注释`；trim 后为空的项忽略。

3. 已完成切片的 HEAD 放行规则（finish_build.mts）:
   - `slice.status === "verified"` 时维持严格校验：`git.head === slice.build.source_commit`。
   - `slice.status === "completed"` 且 `git.head !== slice.build.source_commit` 时，通过 `git diff --name-only <source_commit>..HEAD` 检查变更文件；仅当全部变更路径均位于 `.cw/` 下或等于 `docs/designs/<slice-id>.md` 时放行，否则按原逻辑抛错退出 1。

4. 钩子执行细节（finish_build.mts）:
   - 使用 `spawnSync(command, { shell: true, cwd: projectRoot, encoding: "utf8", timeout: hookTimeoutMs ?? 60_000, env: { ...process.env, CW_SLICE_ID, CW_PROJECT_ROOT, CW_SOURCE_COMMIT, CW_BUILD_DESIGN_PATH } })`。
   - 仅当 `proc.error === undefined && proc.status === 0` 时视为 `ok: true, exit_code: 0`。
   - 失败时优先提取 `proc.error?.message`（如 ETIMEDOUT 标注 timeout）或 `proc.stderr.trim() || proc.stdout.trim()` 的首行/截断摘要（最多 300 字符）作为 `error`，向 `process.stderr` 输出：
     `[cw-build:finish] WARNING: post-finish hook #${index + 1} failed (${detail}): ${command}`
   - `FinishBuildOptions` 可保留内部测试参数 `hookTimeoutMs?: number`（不暴露为 CLI flag，仅用于单元测试快速验证超时非阻断分支）。
```

</details>
