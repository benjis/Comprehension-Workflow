# Changelog

## [0.8.1] - 2027-01-02

### Principles 1–8 Workflow Alignment & Cross-Language Deterministic Verification Hardening (P0–P2)
- **Inner-Loop Safety, Cross-Slice Handoff & Planning Polish (Batch 1–3, Principles 1–8)**:
  - **Batch 1 (Inner-Loop Safety & Cross-Slice Handoff)**: Added `Upstream Slice Handoff` (`Blocked by` → upstream `build-design.md`) and `Interface Immutability & Dependency Hygiene` in `skills/cw-design/SKILL.md`; strengthened `skills/cw-build/SKILL.md` with full/adjacent regression suite discipline, a 4-point Anti-Shortcut Audit in Verifier Hard Failure #2, unapproved public interface/dependency blocking in Hard Failure #3, and concise `Downstream Handoff` notes under `## Structural Delta`.
  - **Batch 2 (Contract Hygiene, Majority-Solution Critique & Unified Verifier Config)**: Added conditional producer–consumer contract alignment, idempotence, and non-swallowing/non-leaking error-handling rules across `cw-design` and `cw-build`; added `"majority solution"` vs. project-fit critique to `skills/cw-design/assets/adversarial-reviewer.md`; unified `cw-build` external verifier override to check `.cw/config.yaml` (`build.verifier.command`) before `$CW_VERIFIER_CMD` (and synced `README.md` / `README.zh-CN.md`).
  - **Batch 3 (Tracer Bullet Path & Conditional UI/CLI Theme Contract)**: Added `Tracer Bullet: Yes | No` (Phase 1 Core Backbone vs. Phase 2 Enhancements) tagging in `skills/cw-slices/SKILL.md`; added conditional `### Visual / CLI Theme Contract` / `### 视觉与 CLI 主题契约` under `## Usage` in `cw-design` and `assets/design-draft.md` (omitted for backend-only slices).
- **Phase P0 — Cross-Language Deterministic Anti-Cheat Gates & Shuffled Tests**:
  - **Execution Boundary Hardening**: Persisted `design.trace_sha256` on design approval (`approve_design.mts`) and enforced tamper detection + on-disk `code`/`test` anchor existence checks in `validate_build_trace.mts`; updated `verify_build_design.mts` to execute `--test` commands by default (`--skip-test-exec` for controlled unit tests) and cross-check `--gaps` against visible `⚠️` gap items.
  - **Cross-Language Read-Only Locks & Escape Scan (`check_blast_radius.mts`)**: Hard-blocked undeclared modifications/deletions of pre-existing tests, cross-language configs (JS/TS, Ruby, Python, Go, Rust), `.cw/config.yaml` `build.locked_paths`, and existing files on greenfield slices directly via Git `base_commit..HEAD` (zero `state.json` bloat); added self-hosting-safe extension-routed diff scanning for type/linter escapes (`as any`, `as unknown as`, `@ts-ignore`, `@ts-expect-error`, `biome-ignore`, `eslint-disable`, `rubocop:disable`, `T.unsafe`, `# type: ignore`, `# noqa`, `cast(Any`, `//nolint`, `#[allow(`).
  - **Order-Independence & Isolation**: Added `vitest.config.ts` (`clearMocks`, `restoreMocks`, `unstubEnvs`), enabled `--sequence.shuffle.files --sequence.shuffle.tests` in `npm run test:ts`, elevated Biome `noExplicitAny: "error"`, and added multi-ecosystem shuffle guidance + `.cw/config.yaml` `build.test.shuffle_command` support.
- **Phase P1 — Cross-Language LCOV-First Diff Coverage Triage**:
  - Added zero-dependency `src/cw-build/audit_diff_coverage.mts` (`skills/cw-build/scripts/audit_diff_coverage.mjs`) normalizing absolute/relative paths to repo-relative POSIX paths, parsing `lcov.info` (preferred) and V8/Istanbul `coverage-final.json`, degrading gracefully (`status: "skipped"`, `exit 0`) when no coverage report exists, and triaging uncovered diff branches against `trace.build.tmp.json` into `requirement_gaps` (`exit 1`), `exempt_defensive`, and `suspected_scope_creep`.
  - Documented optional **Step C — Diff Coverage Triage** in `skills/cw-build/SKILL.md` and enabled `--coverage.reporter=lcov` in `npm run test:coverage`.
- **Phase P2 — Diff-Scoped Incremental Mutation Testing**:
  - Added `.cw/config.yaml` `build.mutation.command` parsing in `src/cw-design/resolve_config.mts` and optional **Step D — Diff-Scoped Mutation Testing** guidance in `skills/cw-build/SKILL.md` (preserving zero runtime dependencies in `skills/`).
  - Added repo-internal StrykerJS dev gate (`stryker.config.json`, `scripts/run-diff-mutation.mjs`, `npm run test:mutation:diff`) scoped to changed `src/**/*.mts` files with incremental caching, 85% break threshold, and 0s auto-skip when no `src/` files changed.

## [0.8.0] - 2026-12-29

### Exception-First Build Triage, Actionable Trace Diagnostics, Post-Finish Hooks Gate & Headless Outer-Loop Protocol
- **Exception-First Build Pipeline & Semantic Triage (`cw080-01`)**:
  - Updated `src/cw-build/check_blast_radius.mts` (`skills/cw-build/scripts/check_blast_radius.mjs`), `src/cw-build/verify_build_design.mts` (`skills/cw-build/scripts/verify_build_design.mjs`), and `skills/cw-build/SKILL.md` to separate `test_out_of_bounds` findings and surface a top-level `## Needs Attention` / `## 需人工关注` semantic triage summary (`Benign` vs `Needs Attention`, zero-attention fast path).
- **Actionable Trace Diagnostics (`cw080-02`)**:
  - Enhanced `src/cw-build/validate_build_trace.mts` (`skills/cw-build/scripts/validate_build_trace.mjs`) error messages with copy-pasteable `Fix:` guidance for reversed edges, wrong relations, combined direction+relation mismatches, coverage gaps with candidate tests, invalid anchors, dangling references, and `--design-trace` baseline violations.
- **Deterministic Post-Finish Hooks & `test_commands` Persistence Gate (`cw080-03`)**:
  - Enforced non-empty `build.test_commands` persistence in `verify_build_design` and `finish_build` before locking `completed` status.
  - Added `.cw/config.yaml` `build.post_finish.hooks` parsing in `src/cw-design/resolve_config.mts` and sequential, non-blocking execution in `src/cw-build/finish_build.mts` after persisting `completed`, exposing `CW_*` env vars and warning without rollback on hook failure or invalid UTF-8 config.
- **Headless Outer-Loop Protocol & Strict Blast Radius Path Validation (`cw080-04`)**:
  - Added `--headless` / `CW_HEADLESS` auto-finish guardrails in `finish_build` (allowing auto-finish only when `Needs Attention` is zero and `coverage.gaps == 0`) and strict Blast Radius path validation in `src/cw-design/validator.mts` and `src/cw-build/check_blast_radius.mts`, with matching protocol docs in `cw-design` and `cw-build`.

## [0.7.6] - 2026-12-28

### Standalone `dumb-it-down` Skill, Built-In Adversarial Design Review, `.cw/config.yaml` & 3-Action Approval Gate
- **Standalone `dumb-it-down` Skill (On-Demand)**:
  - Added `skills/dumb-it-down/SKILL.md` as a standalone, general-purpose, strictly read-only plain-language technical design translator (5-part mental model: One-Sentence Mental Anchor, End-to-End Timeline, Rules & Gray Areas, Under the Hood, and Easy to Change vs. Hard to Undo).
  - Registered `dumb-it-down` in `lib/index.js` (DSH plugin, 7 skills total) and `scripts/dev-{install,uninstall}.mjs` (default `cw-dev-dumb-it-down`).
- **Built-In Adversarial Design Review (`cw-design`)**:
  - Added `skills/cw-design/assets/adversarial-reviewer.md` for single-shot, clean-context, read-only design review with anti-over-engineering guardrails (single pass, max 5 findings, strictly `🔴 Blocker` or `🟡 Tradeoff`, no style nitpicks or speculative abstractions).
  - Wired automatic execution right after `validate_draft.mjs` passes, presenting an **Adversarial Review Triage Table** (`Accept` / `Reject` recommendation + rationale) alongside `design.md` for single-pass human review.
- **Optional Project-Level `.cw/config.yaml` Support**:
  - Added zero-dependency resolver `src/cw-design/resolve_config.mts` (`skills/cw-design/scripts/resolve_config.mjs`) to read optional `<project_root>/.cw/config.yaml` for `design.adversarial_review.command` (prompt passed via `stdin`, findings read from `stdout`) and reserved `build.verifier.command`.
  - When `.cw/config.yaml` is absent or `command` is empty, `cw-design` defaults to invoking a clean-context read-only host sub-agent.
- **Human-in-the-Loop Polish & Docs**:
  - Aligned the `cw-design` approval menu into a 3-action mirror of `cw-build`: **`Approve`** (lock design), **`Explain`** (strictly read-only delegation to `dumb-it-down`), and **`Revise`** (apply feedback / accepted triage findings and re-validate).
  - Updated `README.md` and `README.zh-CN.md` and added tests covering skill registration, `.cw/config.yaml` fallback/CLI behavior, symlink execution, and `cw-design` / `dumb-it-down` skill contracts.

## [0.7.4] - 2026-12-28

### Optional Upstream Planning Skills, `cw-walkthrough` v2 (Signal-to-Noise Triage), Template/Report Polish & Symlink Entrypoint Fix
- **Optional Upstream Skills (`cw-discover` & `cw-slices`)**:
  - Bundled `skills/cw-discover/SKILL.md` (behavior-only requirement discovery & spec sanitization) and `skills/cw-slices/SKILL.md` (comprehension-sized vertical slicing with `Blocked by` edges and `Risk Hint`).
  - Registered both skills in `lib/index.js` (DSH plugin) and `scripts/dev-{install,uninstall}.mjs`, and updated `README.md` / `README.zh-CN.md` to mark them as **Optional** upstream planning skills alongside the core `cw-design` → `cw-build` → `cw-walkthrough` inner loop.
- **Walkthrough (`cw-walkthrough` — Signal-to-Noise Triage)**:
  - Upgraded `skills/cw-walkthrough/SKILL.md` to a three-tier triage workflow: **L0 Skip (Noise)**, **L1 Business Flow** (Mermaid Call Map + denoised inlined business pseudocode), and **L2 Source Sniper** (real source with high-signal annotations).
  - Kept parent function code blocks intact by placing collapsed `<details>` Inline Peek blocks directly below the parent function instead of splitting mid-function, and replaced example function names with generic ones.
- **Design (`cw-design`)**:
  - Required a compact CLI arguments table (`Option / Argument | Purpose | Default` / `参数 | 作用 | 默认值`) in `## Usage` / `## 用法` whenever a slice introduces CLI subcommands or flags.
  - Required a 1-line `Responsibility` comment for every new data class/struct/record in `## Architecture & Data` / `## 架构与数据` describing which stage's data it represents.
- **Build (`cw-build`)**:
  - Capped `highFanInHotspots` in `src/cw-build/validate_build_trace.mts` (`skills/cw-build/scripts/validate_build_trace.mjs`) to Top 3 by fan-in descending, and omitted the `#### 重点审阅代码` section when symbols have no standout difference.
  - Updated `skills/cw-build/SKILL.md` to avoid duplicating unchanged `Architecture & Data` blocks in `build-design.md` when only localized signature tweaks occur.
- **Bug Fix (`.mjs` Symlink Entrypoint)**:
  - Unified `isMainModule()` across all 9 guarded CLI scripts to compare `fs.realpathSync(path.resolve(process.argv[1]))` against `fs.realpathSync(fileURLToPath(import.meta.url))`, preventing silent exit when invoked through symlinked skill directories.
  - Added `test/scripts/symlink_entrypoint.test.mts` to verify all 10 compiled `.mjs` scripts execute properly via directory symlinks.

## [0.7.3] - 2026-12-25

### End-to-End Traceability (`trace.json`), Triple Verification & Code-First Walkthrough Orchestration
- **Design (`cw-design`)**:
  - Added upper-half traceability gate (`src/cw-design/validate_design_trace.mts` → `skills/cw-design/scripts/validate_design_trace.mjs`) validating `.cw/slices/<slice-id>/trace.json` (`schemaVersion: 1`) on design approval, with collapsed `<details><summary>Extracted Requirements (R1..Rn)</summary>` in `design.md`.
  - Refactored `Core Rules` / `核心规则` into a compact 3-column table (`ID | Rule | Requirement` / `编号 | 规则 | 核心要求`) and `Blast Radius` / `影响范围` into symmetric 🟢 **Added** / 🟡 **Modified** / 🔴 **Deleted** groups.
  - Added an anti-escape neutral handoff gate after design approval (`"Design is locked. Next step: run /cw-build."`).
- **Build (`cw-build`)**:
  - Added full-graph deterministic audit gate (`src/cw-build/validate_build_trace.mts` → `skills/cw-build/scripts/validate_build_trace.mjs`) enforcing requirement immutability, acceptance coverage gaps, and edge-case coverage gaps via atomic temp-file baseline comparison against locked `trace.json`.
  - Upgraded `build-design.md` to **Triple Verification** (Deterministic Graph Audit + Automated Test Evidence split into Core Rules & Edge Cases tables + Independent Verifier Semantic Review) and added `@vitest/coverage-v8` (`npm run test:coverage`) support.
- **Walkthrough (`cw-walkthrough`)**:
  - Replaced top-level Mermaid diagrams, codebook lookup tables, and inline `[R1, D2]` tags with behind-the-scenes `trace_guide` (`reading_order` sorted by hotspot impact + `symbol_context` with deduplicated plain-language requirements, designs, and covering tests) in `src/cw-walkthrough/trace_overview.mts` and `src/cw-walkthrough/load_context.mts`.
  - Refactored `skills/cw-walkthrough/SKILL.md` into a 3-layer code-driven walkthrough rhythm (short reading route → plain-language intent + Code-First Inline Peek + collapsed fallback tests) with an anti-boilerplate rule for zero-code-node slices.

## [0.7.2] - 2026-12-24

### Multi-Agent Native Thin Wrappers, Zero-Drift Manifest Sync & `cw-prefs` Rename
- **Multi-Agent Native Thin Wrappers**:
  - **Claude Code**: Added `.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json` (`plugin.name = "cw"`, `marketplace.name = "comprehension-workflow"`, `source: "./"`), reusing root `skills/` directly (`/cw:cw-design`, `/cw:cw-build`, `/cw:cw-walkthrough`, `/cw:cw-prefs`).
  - **OpenAI Codex CLI**: Added `.codex-plugin/plugin.json` and `.agents/plugins/marketplace.json` (`source.path = "./"`), verified with `codex-cli 0.144.5`. Narrowed `.gitignore` from `.agents/` to `.agents/skills/` so the marketplace manifest is tracked.
  - **OpenCode**: Documented native zero-config Skills Directory discovery (`.opencode/skills/`, `~/.config/opencode/skills/`, `.agents/skills/`, `.claude/skills/`) without adding a heavy npm runtime plugin wrapper.
  - **Dev Installer**: Extended `scripts/dev-install.mjs` and `scripts/dev-uninstall.mjs` with `--target <agents|opencode|claude>` (default `agents`).
- **Zero-Drift Manifest Sync**:
  - Added `scripts/sync-manifests.mjs` (`npm run sync:manifests` / `npm run check:manifests`) with `package.json` as the single source of truth for `version`, `description`, and `license`.
  - Added `test/manifests/manifests.test.mts` to enforce JSON validity, cross-manifest naming/version consistency, `skills/` alignment with `lib/index.js`, and clean DSH npm tarball contents. Integrated `check:manifests` into `npm run check`.
- **Docs**:
  - Refactored `README.md` and `README.zh-CN.md` into a progressive disclosure layout with multi-agent native installation instructions.

### Breaking Changes
- **Renamed `cw-learn` → `cw-prefs`**: Renamed the personal preferences skill across `skills/cw-prefs/`, `src/cw-prefs/prefs_store.mts`, `skills/cw-prefs/scripts/prefs_store.mjs`, `test/cw-prefs/prefs_store.test.mts`, `tsconfig.cw-prefs.json`, `lib/index.js`, `scripts/dev-{install,uninstall}.mjs`, and all `SKILL.md` references.
- **Preferences path & env var**: Migrated default storage from `~/.config/cw/learnings/` to `~/.config/cw/prefs/` and environment variable from `CW_LEARNINGS_DIR` to `CW_PREFS_DIR`. No backward-compatible shim for legacy `learnings` paths is kept.

## [0.7.1] - 2026-12-23

### Readiness Gate, Causal 5-Section Reorder, Blast Radius Gate, 1+1 Context Isolation & Code-First Inline Peek
- **`cw-design`**:
  - Added an objective **Readiness Gate** (rejecting oversized slices > ~1.5 screens or missing core behavior / blocking product forks without ceremonial process checks), **Match Format to Information Shape** under Plain-Language Standard, **Primary Deliverable Visibility** (including Prompts/Skills/templates/configs/user-facing copy), and **Adequacy & Active Pruning** (Single-Caller Ban, No Speculative Knobs, No Backward Compatibility by Default, Explicit Pruning Budget).
  - Reordered and simplified the 5 mandatory sections into causal order: `Goal & Scope` (`目标与范围`) → `Usage` (`用法`) → `Business Rules` (`核心业务逻辑`) → `Assumptions & Trade-offs` (`前提与关键取舍`, with `不可逆取舍`) → `Architecture & Data` (`架构与数据`).
  - Split `Blast Radius` into `Touch / Modify` and `Prune / Retire`, added 1-line Caution notices under `Business Rules` and `Assumptions & Trade-offs`, removed `Open Decisions` and `Reversible / Local Implementation Choices`, restricted `Usage` to code/API/CLI contracts (`N/A — ...` for visual-only slices), and updated `validator.mts` / `validator.mjs` with full Vitest coverage.
- **`cw-build`**:
  - Breaking-aligned `verify_build_design.mts` / `verify_build_design.mjs` to enforce the v0.7.1 5-section causal order and bilingual headings.
  - Added a zero-dependency deterministic Blast Radius gate (`src/cw-build/check_blast_radius.mts` → `skills/cw-build/scripts/check_blast_radius.mjs`) comparing declared `Touch / Modify` + `Prune / Retire` paths (exact, wildcard, directory prefix, greenfield escape hatch) against `git diff --name-status <base_commit>..HEAD`, with pure JSON on `stdout` and out-of-bounds warnings on `stderr` (`exit 1`).
  - Upgraded `SKILL.md` to **"1 Main (Builder) + 1 Fresh Read-Only Subagent (Independent Verifier & As-Built Summarizer)"** context isolation, added **Single-Caller Ban** and **`Prune / Retire`** checks with **Anti-Nitpick Calibration**, and formalized build engineering discipline (**Stop-on-Policy-Gap**, **3-Round Retry Circuit Breaker**, **Fresh Verification Discipline**, and **Conditional PBT**).
  - Slimmed `build-design.md`: full bilingual top-level headings (`Structural Delta` / `结构偏差`, `Verification & Coverage` / `验证与覆盖`, `Delivered Files` / `交付文件`), grouped 1-to-1 verification checklist with optional Branch Coverage summary, 🟢 **Added** / 🟡 **Modified** / 🔴 **Pruned** file grouping, and deterministic stripping of construction-phase `Agent Guardrails`.
- **`cw-walkthrough`**:
  - Refactored `skills/cw-walkthrough/SKILL.md` into **Code-First Zero-Jump Inline Peek**: removed duplicate L1 `Structural Delta` / `Rulings` summaries, displays real entry source code directly with inline default-collapsed `<details><summary>↳ Peek callee (path:lines)</summary>` blocks (skipping trivial 1-line helpers and single-file call maps), enforces a high-signal inline annotation whitelist (`// ↳` real data transformations, `// !` implicit logic & counterfactuals, optional `// [TargetLang→FamiliarLang]` cross-language syntax bridging), and adds non-intrusive language-preference calibration.
  - Fixed `src/cw-walkthrough/load_context.mts` (`skills/cw-walkthrough/scripts/load_context.mjs`) CLI direct-execution detection via `fs.realpathSync` so symlinked installations (e.g., `npm run dev:install`) execute reliably.

### Breaking Changes
- **`design.md` & `build-design.md` section order and headings**: `cw-design` (`validate_draft.mjs`) and `cw-build` (`verify_build_design.mjs`) no longer accept the legacy v0.7.0 section order (`Architecture & Data` at position 3) or legacy headings (`Rules & Edge Cases`, `规则与边界情况`, `假设与权衡`, `不可逆权衡`), and `verify_build_design.mjs` now requires `## Delivered Files` / `## 交付文件` and rejects leftover construction-phase `Agent Guardrails` blocks.

## [0.7.0] - 2026-12-22

### Clean-Slate TypeScript / Node.js Architecture (4 Standalone Zero-Dependency Skills)
- **Four standalone skills (`skills/cw-{design,build,walkthrough,learn}/`)**: Replaced the monolithic Ruby-orchestrated `cw` command with four natural-language-driven skills backed by thin, zero-runtime-dependency Node.js (`.mjs`) gate scripts compiled from TypeScript (`src/cw-*/*.mts`, Node.js 18+ only):
  - **`cw-design`**: Bilingual, de-jargonized 5-section design drafts (with mandatory `Blast Radius` and collapsed `<details>Agent Guardrails</details>`), single mutable draft (`.cw/slices/<id>/design.md`), and deterministic `validate_draft.mjs` + `approve_design.mjs` (SHA-256 locking & `--supersede`).
  - **`cw-build`**: Natural-language autopilot covering Behavioral Contract extraction, dual-layer TDD (Acceptance + public-interface Unit Tests), autonomous micro-decisions, 2-round diagnostic repair, diff-first independent verification (with optional `CW_VERIFIER_CMD` cross-model hook), upgraded `build-design.md` (human status table + folded `Machine-Verified Evidence`), and 3 thin gates (`start_build.mjs`, `verify_build_design.mjs`, `finish_build.mjs`) with strict `HEAD` binding and `.cw/` dirty-tree exemption.
  - **`cw-walkthrough`**: 100% strictly read-only walkthroughs (zero workspace edits, zero instrumentation/rollbacks, zero quiz) featuring dual-mode routing (CW Slice via `load_context.mjs` + any file/method/commit/diff), L1 cross-file Execution Spine, and L2 real source with `// ↳` inline data-shape annotations and counterfactual notes.
  - **`cw-learn`**: Personal preference evolution with 5-level conflict priority, immutable skeleton guardrails, 5 anti-bloat operations (`add`, `clarify`, `replace`, `consolidate`, `retire`), explicit human Diff approval, and `learning_store.mjs` (`read` + optimistic-concurrency `apply --before-sha256`).
- **Removed legacy Ruby runtime & scripts**: Deleted `skills/cw/`, `spec/`, `bin/`, `scripts/`, `Gemfile`, `Gemfile.lock`, `.rubocop.yml`, and `VERSION`. Updated `lib/index.js` (DSH plugin) to mount all 4 skills with zero Ruby checks, consolidated `tsconfig.base.json`, and migrated GitHub Actions CI to pure Node.js (`20` / `22`) running `build`, `git diff --exit-code skills/`, `typecheck`, Biome `lint:ts`, and Vitest (`test:ts`).

### Breaking Changes
- **State & artifact directory**: Replaced `.comprehension-workflow/implementation-slices/` with `.cw/state.json` + `.cw/slices/<slice-id>/{design,build-design}.md`. Legacy v0.6.x slices are not migrated.
- **Personal learnings path**: Replaced `~/.config/comprehension-workflow/policies/` and `CW_PERSONAL_POLICY_DIR` (including language-specific subdirs) with 3 flat phase files at `~/.config/cw/learnings/{design,build,walkthrough}.md` (overridable via `CW_LEARNINGS_DIR`).
- **Command surface**: Removed the monolithic `/cw` router in favor of invoking the 4 standalone skills (`cw-design`, `cw-build`, `cw-walkthrough`, `cw-learn`) directly.

## 0.6.5-dev1

### Single-Source `skills/cw/` & Simplified Command Surface
- **Single source of truth (`skills/cw/`)**: Removed duplicate `skill/`, `templates/`, and `lib/comprehension_workflow/` trees (preserving `lib/index.js` for the DSH plugin). `skills/cw/` now holds the canonical Markdown guides, templates, and Ruby runtime (`skills/cw/runtime/`). Replaced `bin/comprehension-artifacts` with a thin 3-line forwarder, simplified `GuidePaths` and `SkillPackage` (now syncing only `VERSION`, `CHANGELOG.md`, and `SHA256SUMS`, ignoring `.DS_Store`), and enabled RuboCop across `skills/cw/runtime/**/*.rb`.
- **Streamlined `cw` command surface (breaking change)**: Hard-removed legacy commands (`start`, `resume`, `refine`, `init`, `help`) in favor of 7 focused commands: `status`, `design`, `implement`, `walkthrough`, `learn`, `policy` (including `policy init`), and `version`. `design` now starts new slices or continues design work, and `implement` resumes open slices or enters refinement on conformant verification.

## 0.6.4-dev3

- **Design Standard triage & responsibility matrix**: Updated `skill/references/design/standard.md` with the **Human–AI Routing Rule** (three-question top-level triage where context overrides topic), the **Design Responsibility Matrix** (business logic, security & trust, frontend & UX, data lifecycle & contracts, external side-effects & cost, engineering hygiene & reliability), and expanded the defensive edge-case routing category to explicitly include implementation-level security hygiene.

## 0.6.4-dev2

- **Walkthrough rollback guardrails**: Updated `skill/references/walkthrough/walkthrough.md` to require strictly sequential execution (wait for instrumentation edits to finish before invoking `walkthrough capture`) and a post-capture `git status --porcelain` check to catch delayed editor-buffer flushes. Added `ensure_clean_after_reset!` in `Walkthrough::Session#rollback_and_cleanup` to surface a dirty working tree immediately after `git reset --hard` while still cleaning up trace and lock files.

## 0.6.4-dev1

### Runtime-Grounded Walkthrough (Two-Phase Capture)
- **Two-Phase Capture Ruby backend (`walkthrough begin`, `capture`, `abort`)**: Added `ComprehensionWorkflow::Walkthrough` (`Command`, `Session`, `ProcessRunner`, `TraceReader`, `Error`) under `bin/comprehension-artifacts --project DIR walkthrough ...` (no `--slice` required) to enforce clean-Git preconditions, lock `baseline_sha` and `/tmp/cw-trace-<run_id>.jsonl` in `.git/cw-walkthrough-lock.json`, execute target test commands in an isolated process group, and unconditionally revert temporary instrumentation via `git reset --hard <baseline_sha>` in `ensure`.
- **Guardrails, truncation & crash recovery**: Added `stale_lock_present` detection on `begin`, `walkthrough abort` recovery, `--timeout <seconds>` (default `30`) process-group termination (`SIGTERM` -> `SIGKILL`), malformed/incomplete JSONL line skipping (`skipped_lines`), and deterministic caps (5 hits per `file:line`, 50 total events, 2000-char payload truncation with length indicator).
- **Agent orchestration & Structural Signal presentation**: Updated `skill/references/walkthrough/` (`walkthrough.md`, `standard.md`, `source-targets.md`) and `interaction.md` so `cw walkthrough [target]` silently orchestrates Two-Phase Capture using a single representative happy-path test and 6 cross-language instrumentation rules, presents noise-free Structural Signal explanations in chat (ADR-0003), and falls back explicitly to **Static Fallback** when runtime capture is unavailable.

## 0.6.3

### Design Phase — Cognitive-Load Reduction & Mechanical Guardrails
- **Mental Model → Markdown Presentation & inline `Agent Guardrails`**: Kept the five-section structure (`Goal & Scope`, `Usage`, `Sketch & Data`, `Rules & Edge Cases`, `Assumptions & Trade-offs`) while folding agent-only constraints (`Out of Scope / Non-Goals`, `Detailed Schemas, Templates & File Layouts`, `Technical-Defensive Edge Cases & Test Checklist`, `Reversible / Local Implementation Choices`) into inline `<details>` blocks that remain binding for requirements extraction, implementation, and independent verification.
- **Skeleton-first `Sketch & Data`**: Placed the Core Domain & Collaboration Skeleton before any conditional, purpose-fit Mermaid diagram (forbidding redundant linear flowcharts), with separate `Input:` and `Output:` lines carrying semantic meaning and concrete example values at entry/transformation/exit boundaries.
- **Mechanical classification rules**: Embedded four domain-agnostic litmus tests — the **Reasonable Disagreement Test** (+ 4 negative categories routed to `Agent Guardrails` and no duplication with `Usage`), `Core Invariants (Max 3–5)`, a 3-column `Assumptions` table placed before the 4-item **One-Way Door Trade-offs** whitelist, and explicit `None — ...` anti-completion-bias escape hatches.

### Phase 2 — Personal Policy, `cw learn`, & As-Built Deliverables
- **Layered Personal Policy auto-discovery & visibility**: Added deterministic, `realpath`-deduplicated discovery for `policies/<phase>.md`, `policies/<phase>/*.md`, `policies/<lang>.md`, `policies/<lang>[-_]*.md`, and `policies/implementation/<lang>/*.md`, `ignored_files` reporting in `cw policy`, subdirectory `propose`/`apply`, and `loaded_policies` visibility in phase-entry CLI outputs.
- **Streamlined `cw learn`**: Persisted pending proposals in `<policy_dir>/.pending/<sha256>.json` so `apply <SHA256>` requires only the digest, added exact `diff -u` output and rule-level `add` (`"rule"`) append mode to `propose` (plus `--init`), and preloaded `existing_policies` in `interact learn`.
- **Upgraded `build-design.md` & Verified Review**: Added GFM status badges (`🟢 As Designed`, `🔵 Added`, `🟡 Modified`, `🔴 Removed`) and a skeleton ```` ```diff ```` to `## Structural Delta`, `<details>` folding for verbatim unchanged sections, a 1:1 `## Verification & Coverage` matrix (`✅ Tested` / `⚠️ Not Tested`), and explicit coverage counts and gap reasons in Verified Implementation Review.

### Debugger-Style Walkthrough, Latency Compression & Codebase Cleanup
- **Chat-first Debugger-Style Walkthrough**: Replaced default-to-disk 4-section walkthroughs with ~1–1.5 screen chat-first debugger traces (3–5 high-value breakpoints, State-Delta table, 15–30 line inline-annotated excerpts, collapsible `<details>` edge path, opt-in Markdown export only, and 2–3 interactive **Step Into** follow-ups).
- **Agent round-trip optimizations**: Inlined the `interact` CLI command in `SKILL.md`, auto-included `diff` in `draft` stdout for `v2+`, preloaded walkthrough policy in `interact walkthrough`, removed redundant `resume` calls, and added runtime-resolved `next_guides` paths to `interact`, `create`, `approve`, and `write`.
- **Domain-organized `lib/` & pruning**: Reorganized `lib/comprehension_workflow/` into `design/`, `implementation/`, and `policy/`, merged micro-files (`artifact_error.rb` + `unique_json_object.rb` into `record_fields.rb`, `design/approve.rb` + `feedback.rb` into `design/decision.rb`), and removed the redundant `examples/personal-comprehension-policy/` directory.

## 0.6.2

- **DeepSeek Harness (DSH) minimal plugin wrapper**: Added `package.json` (`dsh-comprehension-workflow`), `cordis.patch.yml`, and `lib/index.js` so Comprehension Workflow can be loaded as a DSH plugin, mounting `skills/cw` (symlink with copy fallback) with lifecycle cleanup and a non-blocking Ruby 3.3+ startup check. No breaking changes to the core workflow.

## 0.6.1

- **Design & Build Design `Sketch & Data` enhancements**: Required minimal external input/configuration example schemas when slices involve YAML/JSON config or external API input, and required concise one-line responsibility comments on every public and core collaboration method in both initial Design Drafts and `build-design.md` skeletons.
- **Build Design (`build-design.md`) standalone as-built design & `status` hints**: Upgraded `build-design.md` from a delta-only snapshot to a complete, standalone as-built design merged from the full `Approved Design` (`versions/vN/vN.md`) plus the `Structural Delta`, updated `Sketch & Data` (Mermaid collaboration diagram, public/core skeleton, and source/test file layout), and verbatim unchanged sections (`Goal & Scope`, `Usage`, `Rules & Edge Cases`, `Trade-offs`). Added optional `structural_decisions` on `implementation/<n>.json`, on-demand `build-design.md` generation after `conformant` Independent Verification (updated or removed on `refine` if structural delta is eliminated), and real-time `build_design` status hints (`pending`, `stale`, `current`) in `comprehension-artifacts status` and `interact status` during Verified Developer Review without blocking `finish`.
- **Mandatory Acceptance / Unit Test layering**: Enforced clear separation between Acceptance Tests (`spec/acceptance/`) and Unit Tests (`spec/unit/`), required public-interface-only Unit Tests for every newly created or split behavioral class/module (excluding pure methodless `Data.define`/`Struct` value objects), and required Independent Verification to report missing Unit Tests as findings.
- **`cw version` command**: Added `version` to `cw` / `cw-dev` interactive commands and allowed pre-release suffixes (such as `0.6.1-dev`) in `VERSION`.
- **Documentation**: Restored dedicated `Installation` sections in `README.md` and `README.zh-CN.md`.

## 0.6.0

- **Branch isolation in the current checkout**: `prepare-source [BASE_BRANCH]` now creates or switches to `feat/implementation/<slice-id>` directly in the active repository or worktree instead of forcing a new external worktree, while requiring a clean working tree (ignoring untracked `.agents/` and `.comprehension-workflow/` directories) and preserving discovery of existing worktrees.
- **Streamlined Design, Implementation, and Verification**: Replaced the legacy web review server with five-section Markdown Design Drafts, added atomic `commit-source` test-and-commit locking, and removed `file_manifest` / `implementation-discoveries` in favor of `git_commit` source verification.
- **Debugger-style Walkthroughs with persistence**: Added target-granularity depth control, Mermaid syntax safety rules (`snake_case` prefixed IDs and double-quoted labels), and default persistence to `.comprehension-workflow/.../walkthroughs/<slug>.md` with concise chat summaries and file links.

## 0.5.1

- Install the `cw` Skill for the full workflow, refinement, and on-demand walkthroughs. Invoking it without a subcommand shows checked status.
- Set up and inspect optional Personal Policy with `cw init` and `cw policy`. Use `cw learn` to propose a reusable preference for approval.

## 0.5.0

### Personal preferences

- Keep Design, Implementation, and Walkthrough preferences in a Markdown directory you own. Set `CW_PERSONAL_POLICY_DIR` to use it across projects or worktrees. The workflow can propose updates based on feedback, and you decide which changes to save.

### Walkthroughs and verified changes

- Install **Comprehension Walkthrough** as a standalone Skill. Ask it to explain a file, method, selection, commit, diff, or Workflow slice using the actual source.
- After independent verification, choose **Review / Explain**, **Refine**, or **Finish**. Review / Explain uses the Walkthrough Skill. A refinement that preserves the approved behavior uses the existing tests and gets fresh independent verification.

### Design and implementation

- Use the updated Design Standard and template to show who owns each important operation, its inputs and results, its effects, and the trade-offs behind significant choices.
- Use **RED → GREEN → REFACTOR** for genuinely new executable behavior at both the acceptance and unit test levels. Reuse prepared acceptance tests, record existing passing tests as a baseline, and explain when additional unit tests are unnecessary. Independent verification checks the applicable suites against the same source version.

## 0.4.1

- Add multiple inline annotations to a single Design Review target. Each comment keeps its own category and can be edited or removed individually before submission.
- Use the updated Design Standard to choose the simplest design that covers the full slice. Check whether existing components can meet the need, and preserve required guarantees and important failure paths when simplifying.

## 0.4.0

### Design and review

- Use the new Structured Behavioral Pseudocode specification to describe expected behavior, important decisions, and failure paths in readable, indented steps.
- Add inline annotations to concepts, responsibilities, data structures, data flows, rationales, and pseudocode blocks. Use the **Simplify / Remove** and **Split / Decompose** categories to flag where the design needs less complexity or clearer boundaries.
- **Approve Design** approves the exact draft on screen. **Submit Feedback** records clarifications or localized changes for the next minor draft revision, such as `v1.0 → v1.1`. **Reject with Reason** sends the design back for a major revision, such as `v1.1 → v2.0`. Each revised draft requires explicit approval. New clarification requests use **Submit Feedback**. Previously saved clarification records can still be resumed.

### Implementation and verification

- Use a red, green, refactor cycle for suitable implementation and repair work. Run the relevant acceptance tests against the final candidate and retain test evidence.
- When Git is usable, work on an isolated `feat/implementation/<slice-id>` branch. The Commit Gate runs required tests and commits only selected changes, or reuses a matching commit. Independent verification uses the full commit SHA. A file manifest and snapshot remain available when Git is unsuitable.

### Completion

- Export the Completion Walkthrough to Markdown with `completion-markdown` after Technical Completion. Read verified source excerpts, explanations, evidence, and known gaps offline.

## 0.3.1

- Install the self-contained Comprehension Workflow Skill directly with `npx skills add benjis/Comprehension-Workflow`. The package includes the Ruby Controller, templates, policies, and both review pages.
- Use project-level or global installation with Skills CLI. Link and copy modes are covered by installation tests. Individual agents' full workflow compatibility has yet to be verified.
- If you installed 0.3.0 with `bin/release`, follow the README migration steps before installing into the same scope.
- Maintainers can prepare and publish releases with `bin/manage-release`. The release guide covers validation, manual publication, and recovery.

## 0.3.0

- Open the interactive Completion Review by default after Technical Completion. The static walkthrough remains available for offline reading.
- Track Human Comprehension sign-off separately from Functional Conformance and Comprehension Delivery. Resume from saved sign-off, pending feedback, or clarification even if the original command output was lost.
- Save clarification answers and reopen the same review. Browser confirmations explain how to resume if the Agent's turn ended.
- Accept feedback on valid walkthroughs with explicit explanation gaps. Preserve technical Completion for historical slices without a usable walkthrough.

## 0.2.1

- Design Review waits for the human decision whenever the Agent's runner supports it. If the turn must end, the Agent checks the saved state and tells the human to say **Resume Comprehension Workflow**.
- Browser confirmations identify what was saved after approval, rejection, or a clarification question. They explain how to resume if the Agent has stopped.
- `status` and `resume` now list unanswered clarification records while a decision is pending. If the original command output was lost, the Agent can continue from the saved decision or reopen the pending review using the same Design and Focus Basis.
- Added regression coverage for lost command output, interrupted reviews, the approval guard, and release packaging.
