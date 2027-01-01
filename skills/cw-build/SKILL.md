---
name: cw-build
description: Standalone Comprehension Workflow Build skill. Implement an approved .cw/slices/<slice-id>/design.md using Behavioral Contract extraction, dual-layer TDD, deterministic Blast Radius gate, 1+1 clean-context verification, and a slimmed as-built build-design.md locked into .cw/state.json.
---

# `cw-build` — Standalone Build & Verification Skill

Drive implementation and independent verification in natural language, backed by six zero-dependency Node.js gate scripts (`scripts/start_build.mjs`, `scripts/check_blast_radius.mjs`, `scripts/validate_build_trace.mjs`, `scripts/audit_diff_coverage.mjs`, `scripts/verify_build_design.mjs`, and `scripts/finish_build.mjs`). Respect the developer's current Git branch or worktree — never force branch creation or wrap `git commit`.

## 1. Entry Gate & Context

1. Run `start_build.mjs` on the approved draft to verify its SHA-256 against `.cw/state.json`, record `base_commit`, and mark `status: "implementing"`:
   ```sh
   node "/path/to/cw-build/scripts/start_build.mjs" .cw/slices/<slice-id>/design.md
   ```
   - On `exit 1` (e.g., design drift or unapproved slice), stop and direct the developer back to `cw-design`.
2. Check for an optional phase-level personal build preferences file (do **not** load language-specific files):
   - If `$CW_PREFS_DIR` is set, read `$CW_PREFS_DIR/build.md` if it exists.
   - Otherwise, read `~/.config/cw/prefs/build.md` if it exists.
   - If absent, proceed silently with the built-in discipline below.
3. Read the **entire** `.cw/slices/<slice-id>/design.md`, including all collapsed `<details>Agent Guardrails: ...</details>` blocks. Collapsed guardrails are binding during implementation (and are stripped later when generating `build-design.md`).

## 2. Implementation Autopilot (Main Conversation = Builder)

1. **Behavioral Contract Extraction**: Derive a concise in-context checklist of observable requirements, core rules, product edge cases, `Prune / Retire` targets, and defensive guardrails directly from `design.md` (do **not** create ceremonial `requirements/*.json` or `test-plans/*.json` files).
2. **Dual-Layer TDD (RED → GREEN → REFACTOR)**:
   - Write executable **Acceptance Tests** covering the behavioral contract from the outer public entry point first, and confirm they fail for the expected reason (RED).
   - For every newly created or split behavioral class/module, write isolated **Unit Tests** exercising its **public** interface (happy paths, boundaries, error branches — never couple to private internals).
   - **Conditional PBT**: Default to clear example-based TDD. Add Property-Based Testing ONLY when `Core Rules` involve (a) math/billing invariants, (b) parse/serialize round-trips, or (c) state-machine transitions.
   - **Conditional Contract, Idempotence & Error-Hygiene Tests**: When a slice crosses producer–consumer boundaries (API/CLI/module contracts), assert exact payload/format shapes; when operations are retryable or state-changing, include idempotence tests; always assert explicit, non-leaking error handling (never swallow exceptions silently or leak secrets/PII).
   - Implement the smallest clean change to make tests pass (GREEN), then refactor while keeping tests green.
   - **Code Comprehension Baseline**: Optimize for first-read clarity over cleverness or brevity. Prefer flat, explicit control flow, self-explanatory names, and simple duplication over premature abstraction. Write comments only for external *why* or *gotcha* context—never narrate what the code already says.
   - **Zero Production Trace Comments**: Never write `// [R1]` or any traceability tag/decorator comments into production source code; all `Design → Code → Test` mappings live exclusively in `.cw/slices/<slice-id>/trace.json`.
3. **Engineering Discipline**:
   - **Stop-on-Policy-Gap**: If implementation uncovers a missing business decision or policy gap in `design.md`, stop immediately and ask the human to decide. Never guess and hide the decision inside `Structural Delta`.
   - **Autonomous Micro-Decisions**: Only minor, local, reversible engineering details left open by `design.md` may be decided autonomously and briefly noted under `## Structural Delta`.
   - **Fresh Verification Discipline**: Before handing off to the Verifier, always run a fresh check after the **last** code edit following `IDENTIFY` (confirm exact commands) → `RUN` (execute the **full project test suite** with ecosystem-native order randomization whenever supported — e.g., Vitest `--sequence.shuffle.files --sequence.shuffle.tests`, RSpec `--order random`, Pytest `--randomly`, Go `go test -shuffle=on`, or `.cw/config.yaml` `build.test.shuffle_command`; in large monorepos run current plus adjacent/dependent slice test suites, never only the newly added test file) → `READ` (inspect full output and exit code) → `VERIFY` (confirm pass/fail counts). Record that exact regression command via `verify_build_design.mjs --test` (which executes the command deterministically) and never cite cached or pre-edit results.
   - **Retry Circuit Breaker (Max 3 Rounds)**: If tests, gate scripts, or the Verifier reject the slice for **more than 3 consecutive rounds**, stop automatic retries immediately and escalate the current state to the developer—never loop infinitely or weaken tests to force a pass.
4. **Commit Cleanly, Then Run Pre-Verifier Deterministic Audits**:
   - Commit the slice's business files on the current branch/worktree (leaving `.cw/` untracked or git-ignored).
   - **Step A — Blast Radius Gate (`check_blast_radius.mjs`)**: Immediately after committing, run the deterministic Blast Radius gate against `<base_commit>..HEAD`:
     ```sh
     node "/path/to/cw-build/scripts/check_blast_radius.mjs" .cw/slices/<slice-id>/design.md
     ```
     - `stdout` always prints pure JSON (`is_greenfield`, `declared`, `modified`, `added`, `deleted`, `out_of_bounds`, `test_out_of_bounds`, `locked_violations`, `type_escape_violations`).
     - **Hard Red-Light (`out_of_bounds`, `locked_violations`, or `type_escape_violations` non-empty, `exit 1`)**: Undeclared production/config edits (including greenfield edits to existing files), undeclared modifications/deletions of locked cross-language config files or pre-existing test files (plus `.cw/config.yaml` `build.locked_paths`), or newly added type/linter escapes (`as any`, `as unknown as`, `@ts-ignore`, `@ts-expect-error`, `biome-ignore`, `eslint-disable`, `rubocop:disable`, `T.unsafe`, `# type: ignore`, `# noqa`, `cast(Any`, `//nolint`, `#[allow(`) block progress immediately. Builder must **revert unrelated edits / remove escapes** and re-commit, or bounce back to `cw-design`.
     - **Soft Warning (`test_out_of_bounds` only — newly added pure test files, `exit 0`)**: Newly added undeclared pure test files are globally treated as a soft warning (no config toggle) and passed directly to the Independent Verifier for semantic triage (`Benign` vs `Needs Attention`).
   - **Step B — Pre-Verifier Trace Audit (`validate_build_trace.mjs`)**: Before invoking the Independent Verifier, Builder generates `.cw/slices/<slice-id>/trace.build.tmp.json` by extending the still-untouched locked `.cw/slices/<slice-id>/trace.json` with `code` (`file#symbol`) and `test` (`file#testName`) nodes plus `implemented_by`, `verified_by`, and `exercised_by` edges (and any legitimate `design` nodes marked `origin: "build-delta"`, never altering any `requirement` node). Validate it deterministically:
     ```sh
     node "/path/to/cw-build/scripts/validate_build_trace.mjs" .cw/slices/<slice-id>/trace.build.tmp.json \
       --design-trace .cw/slices/<slice-id>/trace.json --markdown
     ```
     - On `exit 1` (e.g., acceptance coverage gap, edge-case coverage gap, requirement tampering, or topology error), keep the locked `trace.json` intact, delete `trace.build.tmp.json`, and fix the gap before calling the Verifier.
     - On `exit 0`, keep `trace.build.tmp.json` as a candidate and pass both deterministic audit outputs (including soft signals such as `test_out_of_bounds`, `unownedCode`, and `buildDeltas`) to the Independent Verifier.
   - **Step C — Diff Coverage Triage (`audit_diff_coverage.mjs`, Optional — Run When Project Enables Coverage)**: If the target project already configures coverage output (cross-language `lcov.info` preferred, e.g., SimpleCov / `pytest-cov --cov-report=lcov` / Vitest `--coverage.reporter=lcov` / `cargo-llvm-cov --lcov`, or V8/Istanbul `coverage-final.json`), run:
     ```sh
     node "/path/to/cw-build/scripts/audit_diff_coverage.mjs" .cw/slices/<slice-id>/design.md \
       --trace .cw/slices/<slice-id>/trace.build.tmp.json
     ```
     - If no coverage report exists yet, the script degrades gracefully (`status: "skipped"`, `exit 0`) without failing the build.
     - Otherwise, uncovered branches on `git diff <base_commit>..HEAD` lines are deterministically triaged into: `requirement_gaps` (**`exit 1`** hard block), `exempt_defensive` (explicit `assertNever` / `c8 ignore` / `v8 ignore` / `nocov` / `pragma: no cover` / `unreachable!`, auto-exempt), and `suspected_scope_creep` (unlinked uncovered diff branches passed to the Independent Verifier for `Needs Attention` triage).
   - **Step D — Diff-Scoped Mutation Testing (Optional — When Configured via `.cw/config.yaml`)**: If `.cw/config.yaml` configures `build.mutation.command` (e.g., StrykerJS for JS/TS, `mutmut` for Python, `cargo-mutants` for Rust, or `mutant` for Ruby) scoped to the slice's `git diff` files, run it after tests pass. Never demand a 100% kill rate (to avoid equivalent-mutant deadlocks; prefer pragmatic thresholds such as `>= 85%` on core logic) and pass any surviving mutant summary to the Independent Verifier and into `build-design.md` (`Machine-Verified Evidence` / `Needs Attention` when high-signal).

## 3. 1+1 Clean-Context Verification, Semantic Triage & As-Built Summarizer

Use a strict **"1 Main (Builder) + 1 Fresh Read-Only Subagent (Independent Verifier & As-Built Summarizer)"** isolation architecture:
- **Default**: Invoke a single fresh, read-only subagent with blank context.
- **Cross-Model / External Override**: Check `.cw/config.yaml` (`build.verifier.command`) first; if absent or empty, fall back to `$CW_VERIFIER_CMD`. When configured, invoke it as an external headless CLI verifier (passing the review prompt via `stdin` and reading verdict + `build-design.md` from `stdout`).
- **Fallback (Harness Without Subagents)**: If the host harness does not support subagents, Main must re-read `approved design.md` and `git diff <base_commit>..HEAD` fresh before writing `build-design.md`.

Pass the Verifier ONLY: `approved design.md`, the locked `.cw/slices/<slice-id>/trace.json`, the candidate `.cw/slices/<slice-id>/trace.build.tmp.json`, `git diff <base_commit>..HEAD`, the `check_blast_radius.mjs` JSON output (including `test_out_of_bounds`), the `validate_build_trace.mjs` output (including `unownedCode` / `buildDeltas`), and the fresh test/lint/typecheck results.

The Verifier MUST verify every contract item from `design.md` and check five hard failure modes (**non-waivable — must return FAIL immediately and NEVER be downgraded to `Needs Attention` or `Benign`**):
1. **Contract Violation**: missing or broken requirement, edge case, or test coverage.
2. **Test Cheating, Shortcuts, or Fabricated Trace Mapping**: silently deleted/skipped existing tests or weakened assertions; shallow mock-only or happy-path-only tests that do not verify real observable behavior; hardcoded outputs, no-op stubs, or unimplemented `TODO` paths; leftover debug logs (`console.log`/`print`) or temp artifacts committed in `git diff`; or forged `code`/`test` mappings in `trace.build.tmp.json` that do not match `git diff`.
3. **Scope Creep & Silent Regression**: unjustified production out-of-bounds edits; unapproved public interface/signature mutations or unapproved external runtime dependencies not declared in `design.md`; removed null/error guards or downgraded error precision; silently broken pre-existing test expectations/adjacent contracts; or verification evidence that only ran the new slice's test file instead of the full/regression suite.
4. **Single-Caller Ban**: diff introduces an interface, factory, base class, or speculative abstraction with only one caller (except isolating external I/O such as network, clock, or filesystem for testing).
5. **`Prune / Retire` Verification**: every legacy path, dead helper, or compatibility shim promised in `design.md` under `Prune / Retire` was actually deleted.

**Semantic Triage (`Benign` vs `Needs Attention`) & Atomic Trace Replacement (Dual-Track Audit / 双轨审计)**:
- Only soft warnings (`test_out_of_bounds`, `unownedCode`) and implementation structural deviations (`buildDeltas`, `Structural Delta`) participate in semantic triage; hard failures are never triaged away.
- The Independent Verifier MUST classify every soft warning and structural deviation as either:
  - **`Benign`**: harmless, clearly scoped supporting change (e.g., extra edge-case test file, thin re-export glue with no behavioral change).
  - **`Needs Attention`**: requires human awareness or sign-off before finishing (e.g., out-of-scope test change affecting another module that is not test cheating, meaningful structural delta, or unlinked behavioral code).
  - If an out-of-bounds test file weakens assertions or causes silent regression, return **FAIL** (do not mark `Benign` or `Needs Attention`).
- When zero items require attention, state explicitly: `0 items need attention` / `0 项需人工关注` (plus a concise summary of any triaged `Benign` items).
- **Atomic Temp-File Replacement (No Persistent `design-trace.json`)**: Only after the Independent Verifier returns **PASS** (confirming `trace.build.tmp.json` matches `git diff` honestly) may Main atomically replace `.cw/slices/<slice-id>/trace.json` with `trace.build.tmp.json` and remove the temp file. On **FAIL**, discard `trace.build.tmp.json` and keep the locked `trace.json` intact.

**Anti-Nitpick Calibration**:
- Issue **FAIL** ONLY for concrete findings in the hard criteria above (contract violation, Test Cheating, Scope Creep / Silent Regression, Single-Caller Ban violation, or missed `Prune / Retire`).
- If all hard criteria pass, immediately return **PASS**—never fail for variable naming, formatting preferences, or subjective style nitpicks.

**Verifier Output Protocol**:
- **On FAIL**: Return only the concrete issue list to Builder for repair (**do NOT generate `build-design.md`**). After Round 1 fails, output an explicit **Root-Cause Diagnosis** before editing; trigger the **Retry Circuit Breaker** after 3 consecutive failed rounds.
- **On PASS**: In the **same** clean-context reply, generate the complete slimmed `build-design.md` for Main to write to `.cw/slices/<slice-id>/build-design.md` and validate with `verify_build_design.mjs`.
- **Design Defect Bounce-Back**: If a genuine design defect is discovered, do **not** write any `design_defect` field to `.cw/state.json`. Stop, explain the defect and impact in chat, and ask the developer to revise via `cw-design` (`approve_design.mjs --supersede`).

## 4. Slimmed `build-design.md` & Verification Gate

Write `.cw/slices/<slice-id>/build-design.md` (produced by the clean-context Verifier on PASS) matching the language of `design.md` (English headings throughout for English drafts; Chinese headings throughout for Chinese drafts):

1. **Metadata header**:
   - `- **Approved Design**: \`revision N\`` (matching `slice.design.revision`)
   - `- **Source Commit**: \`<full 40-char git HEAD SHA>\``
2. **`## Needs Attention` / `## 需人工关注`** *(mandatory first `##` section, right after Metadata header and before `## Structural Delta` / `## 结构偏差`)*:
   - List every item triaged as `Needs Attention` at the top so reviewers see exceptions immediately on the first screen.
   - When zero items need attention, write explicitly: `0 items need attention — all hard gates passed and ready to Finish.` / `0 项需人工关注 — 所有硬门禁通过，可直接 Finish。`, optionally followed by a concise bullet listing triaged `Benign` items.
3. **`## Structural Delta` / `## 结构偏差`**:
   - Status-badged table + compact skeleton diff covering structural changes, autonomous micro-decisions, or justified Blast Radius exceptions, or `None — implementation matches Approved Design (revision N) with no structural delta.` / `无 — 实现与已批准设计（revision N）完全一致，无结构偏差。` When non-obvious constraints, workarounds, or interface gotchas were discovered for dependent slices, append 1–3 concise **Downstream Handoff** bullets (omit if none).
4. **`## Verification & Coverage` / `## 验证与覆盖`** *(explicitly label as Triple Verification / 三重验证: Deterministic Graph Audit + Automated Test Evidence + Independent Verifier Semantic Review; keep the full green verification matrix expanded — NEVER wrap it in `<details>`)*:
   - **Deterministic Graph Audit Block**: embed the exact Markdown output from `validate_build_trace.mjs --markdown` (3-row plain-language status summary table + separate compact tables for high-impact code, unlinked code, or build-delta adjustments when present).
   - **Optional Branch Coverage Summary**: if the repo already configures a coverage tool (e.g., `npm run test:coverage`), report real statement/branch/line coverage and uncovered branches for the changed files; otherwise write `Coverage: N/A (no coverage tool configured)` without installing new dependencies.
   - **Automated Test Evidence (Two Compact Tables, Gap-First)**: split rule and edge-case verification into two independent tables (columns: `状态 | 规则/边界 | 测试文件 | 对应测试场景` or `Status | Rule/Edge Case | Test File | Test Scenario`):
     1. **`### 核心规则验证（自动化测试证据）`** / **`### Core Rules Verification (Automated Test Evidence)`** (`[D1]..[Dn]`)
     2. **`### 边界情况验证（自动化测试证据）`** / **`### Edge Cases Verification (Automated Test Evidence)`** (`[EC1]..[ECn]`)
     - Hoist any `⚠️` Gap rows to the top of their table. Summarize the test scenario in concise plain language inside the table; keep verbatim full test case names inside the collapsed `Machine-Verified Evidence` block below.
   - **`### 独立 Verifier 语义复核` / `### Independent Verifier Semantic Review`**: 1–2 concise `- ✅` / `- ⚠️` bullets covering semantic-only checks that deterministic scripts cannot prove (e.g., no test cheating/excessive mocking, no hidden contract violation, zero production trace comments).
   - **Collapsed Machine Evidence Block**:
     ```markdown
     <details>
     <summary>Machine-Verified Evidence (Not Required for Human Review)</summary>
     - Commands executed, shuffle status (`Shuffle: enabled (<flag/seed>)` or `Shuffle: N/A (runner unsupported)`), pass counts, coverage output, test files, and verbatim case names.
     </details>
     ```
5. **`## Delivered Files` / `## 交付文件`** *(mandatory right after `Verification & Coverage` / `验证与覆盖`; do NOT add an execution trace — code walkthrough belongs to `cw-walkthrough`)*:
   - Compact list grouped by 🟢 **Added** / 🟡 **Modified** / 🔴 **Pruned** taken directly from `check_blast_radius.mjs` output so additions and cleanups stand out at a glance.
6. **Slimmed Approved Design Body (v0.7.1 Exact Order)**:
   - Preserve all 5 top-level sections in exact v0.7.1 causal order (English or Chinese):
     1. `## Goal & Scope` / `## 目标与范围`
     2. `## Usage` / `## 用法`
     3. `## Business Rules` / `## 核心业务逻辑`
     4. `## Assumptions & Trade-offs` / `## 前提与关键取舍`
     5. `## Architecture & Data` / `## 架构与数据`
   - Wrap unchanged sections in `<details><summary>Unchanged from Approved Design</summary>...</details>`.
   - **Avoid Duplicating `Architecture & Data`**: When implementation only introduces localized signature tweaks (not a full redesign), highlight only the changed signatures/parts visibly in `## Architecture & Data` / `## 架构与数据` and collapse unchanged parts inside `<details><summary>Unchanged from Approved Design</summary>...</details>`—never re-expand the entire approved design block verbatim.
   - **Strip Construction Guardrails**: Completely remove all construction-phase `<details><summary>Agent Guardrails: ...</summary>...</details>` blocks (especially unchecked `- [ ]` test checklists and mechanical notes) from `build-design.md`.

Run the verification gate and fix any reported issues until `exit 0` (the dirty-tree check automatically ignores `.cw/`):

```sh
node "/path/to/cw-build/scripts/verify_build_design.mjs" .cw/slices/<slice-id>/build-design.md \
  --test "<test command>" --tested <N> --gaps <M>
```

## 5. Verified Review, Refine & Finish

Present an **exception-first** review summary in chat:
- **Pin `Needs Attention` / `需人工关注` at the very top** of the chat summary (listing every `Needs Attention` item first, or explicitly stating `0 items need attention` / `0 项需人工关注` with a concise summary of triaged `Benign` items when clean).
- Follow with commit SHA, `Tested: X/Y; Gaps: Z` (listing every `⚠️ Gap` explicitly if `Z > 0`), structural delta summary, and a clickable link to `.cw/slices/<slice-id>/build-design.md` (preserving the filename and full expanded verification matrix). Offer:
- **Walkthrough**: inspect the verified commit and `build-design.md` (ready for `cw-walkthrough`).
- **Refine**: make behavior-preserving improvements, commit them, then re-run `check_blast_radius.mjs`, Independent Verification, and `verify_build_design.mjs` (`finish_build.mjs` automatically blocks completion if `HEAD !== source_commit`).
- **Finish**: only after explicit human approval, run:
  ```sh
  node "/path/to/cw-build/scripts/finish_build.mjs" .cw/slices/<slice-id>/build-design.md
  ```
  - Pass `--export-doc` **only** if the developer explicitly asks to export `docs/designs/<slice-id>.md`.
  - **Mandatory `test_commands` Gate**: `finish_build.mjs` refuses to mark a slice `completed` (exit `1`) unless `.cw/state.json` records at least one non-empty runnable test command (global default, no skip flag).
  - **Non-Blocking Post-Finish Hooks**: Immediately after persisting `status: "completed"`, `finish_build.mjs` reads `.cw/config.yaml` (`build.post_finish.hooks`) and executes each configured command in order from the project root (with `CW_SLICE_ID`, `CW_PROJECT_ROOT`, `CW_SOURCE_COMMIT`, `CW_BUILD_DESIGN_PATH` and a 60s per-hook timeout). Hook failures or timeouts emit a clear `stderr` warning and are reported in `post_finish_hooks` JSON output without rolling back `completed` or blocking exit `0`.
- *Gentle passive preference hook*: Do not interrupt normal handoffs; only if the developer gave an explicit reusable build/readability correction during this review, add one brief line at the end asking whether to remember it via `cw-prefs`.

## 6. Headless Mode Protocol (Outer-Loop Integration)

When an outer-loop orchestrator (such as `cw-loop`) explicitly activates headless mode in the prompt (e.g., `HEADLESS`, `HEADLESS MODE`, or `HEADLESS OVERRIDE`) and/or sets `CW_HEADLESS=1` (or `true`) in the environment, follow this deterministic safety protocol after `verify_build_design.mjs` succeeds (interactive mode in Section 5 remains unchanged):

1. **Zero-Attention Auto-Finish**:
   - Only when all hard gates pass, `coverage.gaps == 0`, and the Independent Verifier explicitly declares `0 items need attention` / `0 项需人工关注` in `## Needs Attention` / `## 需人工关注` (with no non-benign alerts or unresolved items), automatically execute:
     ```sh
     node "/path/to/cw-build/scripts/finish_build.mjs" .cw/slices/<slice-id>/build-design.md --headless
     ```
   - This persists `status: "completed"`, runs non-blocking `build.post_finish.hooks`, outputs the completion summary, and **exits immediately**.
2. **Non-Zero Attention Block & Escalation**:
   - Whenever any `Needs Attention` item exists or `coverage.gaps > 0`, **refuse to auto-finish** and leave `.cw/state.json` at `status: "verified"`.
   - As a deterministic safety net, `finish_build.mjs` also rejects completion (`exit 1`, leaving `.cw/state.json` untouched) whenever `--headless` or `CW_HEADLESS=1` / `CW_HEADLESS=true` is active and `Needs Attention` is non-zero or `coverage.gaps != 0`.
   - Pin all `Needs Attention` items at the very top of the final reply alongside the clickable link to `.cw/slices/<slice-id>/build-design.md`, then **exit immediately** so the outer loop escalates to human decision.
