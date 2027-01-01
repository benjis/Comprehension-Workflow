---
name: cw-design
description: Standalone Comprehension Workflow Design skill. Collaboratively align on requirements, draft a high-signal Markdown design at .cw/slices/<slice-id>/design.md, validate it with deterministic Node.js gates, and lock approval into .cw/state.json.
---

# `cw-design` — Standalone Design Skill

Drive interactive design alignment and drafting in natural language, backed by four zero-dependency Node.js gate scripts (`scripts/validate_draft.mjs`, `scripts/resolve_config.mjs`, `scripts/validate_design_trace.mjs`, and `scripts/approve_design.mjs`). Never create, switch, or commit Git branches in this skill — branch management belongs to `cw-build`.

## 1. Entry & Context

1. Pick a short kebab-case `<slice-id>` (matching `/^[a-z0-9]+(?:-[a-z0-9]+)*$/`). Drafts live at `.cw/slices/<slice-id>/design.md` and are edited in place across review rounds.
2. Check for an optional personal design preferences file:
   - If `$CW_PREFS_DIR` is set, read `$CW_PREFS_DIR/design.md` if it exists.
   - Otherwise, read `~/.config/cw/prefs/design.md` if it exists.
   - If no preferences file exists, proceed silently with the built-in standard below.
3. **Upstream Slice Handoff (When `Blocked by` Exists)**: If `.cw/slices/<slice-id>/slice.md` lists `Blocked by` slice IDs, read each upstream slice's `.cw/slices/<dep-id>/build-design.md` (`## Structural Delta` and `## Assumptions & Trade-offs`) before drafting so established contracts and non-obvious gotchas carry forward without bloating context.
4. **Readiness Gate (Information Completeness Check)**: Do **not** check ceremonial process (never ask whether the developer ran requirement discovery, spec, or ticket rituals). Check only two objective red lines before drafting:
   - **Slice too large**: The slice will not fit in ~1.5 screens of visible design (it would spawn a dozen assumptions or 20–30 edge cases, causing review fatigue) → push back and ask the developer to split it into smaller independent slices first.
   - **Missing core behavior or blocking product fork**: You cannot write `Usage` and `Business Rules` without guessing → list the 2–3 concrete missing questions and push back, explicitly stating that CW does not perform requirement discovery and asking the developer to clarify those points before entering design.
   - If both red lines pass (even if the developer only sent 3 casual sentences), read relevant repository context and draft directly.

## 2. Design Standard

Write in plain, natural language matching the developer's working language. Keep the visible human review surface scannable (~1.5 screens) and fold agent-only execution details into inline `<details><summary>Agent Guardrails: ... (Not Required for Human Review)</summary></details>` blocks. Collapsed `Agent Guardrails` remain binding during implementation.

### Plain-Language Standard (Comprehension First)

Write visible sections as if explaining the design to a teammate at a whiteboard. If a paragraph feels denser or harder to read than the code itself, rewrite it simpler before validating.

- **Use Subject → Action → Outcome**: State who does what, and what happens when it fails. Prefer short, active sentences (one idea per sentence) over multi-clause walls of text.
- **Describe concrete behavior, not abstract nouns**: Avoid jargon soup and noun-stacking in visible prose (e.g., *"orchestrate"*, *"leverage"*, *"invariant enforcement"*, *"decoupled deterministic persistence"*).
- **Match Format to Information Shape**: Choose the lowest-friction layout for each piece of information — use 1–2 sentence bullets for standalone rules (never stuff multiple sub-rules into walls of prose), numbered lists for 3+ ordered contracts, and compact tables for 3+ mappings, comparisons, or copy changes. Light topical grouping is fine when helpful, but never use grouping to disguise an oversized slice (still bound by the ~1.5-screen and small-slice red line).
- **Push implementation jargon into `Agent Guardrails`**: In visible sections, explain the *human-visible protection or behavior*; keep low-level mechanism names (e.g., SHA-256, optimistic locking, symlink traversal) inside collapsed `Agent Guardrails` unless the developer must decide on them.
- **Calibration examples**:
  - ❌ *"Enforce state integrity via optimistic concurrency control and atomic persistence."*
  - ✅ *"Before saving, check if the file changed on disk; if it did, stop and ask the user to review again instead of overwriting their edits."*
  - ❌ *"Decouple cross-slice orchestration through a schema-versioned contract boundary."*
  - ✅ *"Each skill runs on its own and only shares `.cw/state.json` to pass the active slice and commit ID to the next step."*

### Primary Deliverable Visibility (Never Hide Core Changes)

- `Agent Guardrails` are ONLY for secondary mechanical execution details—never use them to hide the slice's primary deliverable or core behavior changes.
- When the slice's primary deliverable is a Prompt, Skill, template, config, policy rule, or **user-facing copy / messages**, its behavior and copy changes must appear visibly in `## Business Rules` (and `## Usage` where applicable) for human review.

### Adequacy & Active Pruning Standard (Anti-Bloat)

- **Single-Caller Ban (No Speculative Abstractions)**: Do not introduce an interface, base class, factory, strategy pattern, or generic helper that has only one caller in this slice—unless strictly required to isolate external I/O (network, clock, filesystem) for testing.
- **No Speculative Knobs**: Do not add config options, environment variables, feature flags, or optional parameters not exercised in `Usage`.
- **No Backward Compatibility by Default**: When changing internal behavior or signatures, update all callers directly and delete the old path. Never keep legacy shims, `_v2` duplicates, or fallback branches unless an explicit external/persisted contract in `Irreversible Trade-offs` requires it.
- **Interface Immutability & Dependency Hygiene**: Treat existing public module interfaces/signatures as immutable unless this slice explicitly declares the signature change in `Architecture & Data` (and updates all callers). Prefer standard-library or existing repo utilities; every new external runtime dependency must be explicitly declared and justified in `Irreversible Trade-offs`.
- **Explicit Pruning Budget (Boy Scout Rule)**: When touching existing files, actively identify superseded logic, dead helpers, or redundant branches directly adjacent to this slice and list them under `Blast Radius` (`🔴 Deleted` / `🔴 删除`) so `cw-build` removes them as part of the agreed contract.

### Required Five-Section Structure (Bilingual)

Use the template at [assets/design-draft.md](assets/design-draft.md) and keep all 5 top-level `##` sections in exact causal order (English or Chinese):

| Order | Top-Level Section (Mandatory) | Mandatory Subsections (Gate-Enforced) | Conditional Subsections (Prompt-Guided Only) |
| --- | --- | --- | --- |
| 1 | `## Goal & Scope` / `## 目标与范围` | — | — |
| 2 | `## Usage` / `## 用法` | — | `### Visual / CLI Theme Contract` / `### 视觉与 CLI 主题契约` |
| 3 | `## Business Rules` / `## 核心业务逻辑` | `### Core Rules` / `### 核心规则`, `### Product Edge Cases` / `### 业务边界情况` | `### Security & Permissions` / `### 安全与权限` |
| 4 | `## Assumptions & Trade-offs` / `## 前提与关键取舍` | `### Assumptions` / `### 假设`, `### Irreversible Trade-offs` / `### 不可逆取舍` | `### Migration & Rollback` / `### 迁移与回滚` |
| 5 | `## Architecture & Data` / `## 架构与数据` | `### Blast Radius` / `### 影响范围` | — |

### Section Authoring Rules

- **Goal & Scope**: Write 2–3 plain sentences explaining what this slice delivers. Include a collapsed `<details><summary>Extracted Requirements (R1..Rn)</summary>...</details>` block capturing slice-level business requirements (`R1..Rn`) without crowding the first screen, and fold Non-Goals into `Agent Guardrails`.
- **Usage**: Show **code / API / CLI call contracts only** (including React component calls, Three.js code calls, and concrete rendered terminal output for CLI slices) covering happy path and key failure path. When the slice introduces CLI subcommands or flags/options, include a compact **CLI Arguments table** (`Option / Argument | Purpose | Default` / `参数 | 作用 | 默认值`) right below the examples—never leave flag semantics implied only by scattered examples. Do **not** draw UI interaction diagrams or pure visual/animation showcases; for pure visual/styling slices with no code call interface, write `N/A — ...`.
  - **Conditional `Visual / CLI Theme Contract` / `视觉与 CLI 主题契约`**: Include visibly under `## Usage` ONLY when the slice touches UI or CLI visual presentation (omit for backend-only slices). Specify semantic color/emphasis roles (`success` / `warn` / `error` / `accent` / `muted`), layout/hierarchy rules, empty/error states, and a lightweight verification check (e.g., rendered snapshot, screenshot, or `NO_COLOR`/ANSI assertion).
- **Business Rules**:
  - Keep a **1-line Caution Notice** directly under the heading (not a lecture paragraph) reminding the reviewer that dense, non-negotiable business laws and edge cases follow—push back right here if anything looks wrong.
  - **Core Rules** (3–5 unconditional laws that must never be violated; format as a compact 3-column table `ID | Rule | Requirement` / `编号 | 规则 | 核心要求` with `[D1]`, `[D2]` IDs so it stays visually aligned with `Product Edge Cases` and `Assumptions`).
  - **Product Edge Cases** (compact table of edge cases where two reasonable engineers/PMs could disagree, not already shown in `Usage`; prefix scenarios lightly with `[EC1]`, `[EC2]`, etc., or write `None — ...` / `无 — ...`). Never add a verbose cross-reference matrix in `design.md`.
  - **Conditional `Security & Permissions` / `安全与权限`**: Include visibly here ONLY when the slice involves auth, credentials, user privacy, or permission boundaries. **Never** hide security boundaries inside `Agent Guardrails`. Omit when not applicable.
  - Fold defensive input/parsing/crash checks into `Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist` — conditionally including: *(when crossing module/API/CLI boundaries)* exact producer–consumer payload/field/format/status contracts; *(when state-changing or retryable)* idempotence behavior; and explicit, non-swallowing, non-leaking error handling (no silent empty `catch`, no secrets/PII in errors or logs).
- **Assumptions & Trade-offs**:
  - Keep a **1-line Caution Notice** directly under the heading reminding the reviewer to check defaults and irreversible choices first—if they disagree, push back before reading Architecture.
  - **Assumptions**: 3-column table (`Assumption | Alternative | Impact if Wrong`; prefix entries lightly with `[T1]`, etc.) or `None — ...` / `无 — ...`.
  - **Irreversible Trade-offs**: 4-column table restricted to persisted schemas/layouts, external contracts, new runtime dependencies, or cross-module boundaries (prefix entries lightly with `[T2]`, etc.; or `None — ...` / `无 — ...`).
  - **Conditional `Migration & Rollback` / `迁移与回滚`**: Include visibly here ONLY when the slice involves destructive data/schema changes or irreversible state modifications. Omit when not applicable.
  - Leave local, reversible implementation choices to `cw-build` instead of documenting them here.
- **Architecture & Data**:
  - Present the **Core Domain & Collaboration Skeleton** first (public/core signatures only — no method bodies or private helpers; each method has a 1-line responsibility plus separate `Input:` and `Output:` lines with concrete domain-realistic values, never `<input>`/`<object>`/`<value>`; every newly introduced data class/struct/record such as a `dataclass`, `struct`, or type MUST include a 1-line `Responsibility` comment explaining which stage's data it represents). Strictly obey **Single-Caller Ban** and **No Speculative Knobs**. When a slice primarily updates declarative files (Prompts, templates, configs) with minimal code edits, show only the actually modified code signatures—never invent classes or functions to pad the section.
  - **Mermaid diagrams**: Forbidden for purely linear call chains (e.g., `A -> B -> C`). Draw a Mermaid diagram after the skeleton only when there are branches, loops, state machines, or complex multi-party interactions; quote labels with `#` or `()` and avoid reserved node IDs (`end`, `class`, `click`, `style`, `subgraph`).
  - Include **Blast Radius / 影响范围** grouped by `🟢 Added` / `🟡 Modified` / `🔴 Deleted` (Chinese: `🟢 新增` / `🟡 修改` / `🔴 删除`) for 1:1 visual symmetry with `build-design.md` (omit any group that has no files with no empty lines; for isolated greenfield modules, still support `None — greenfield ...` / `无 — ...`). Every non-group file entry MUST be an unordered bullet starting with a backtick-wrapped repo-relative POSIX path (e.g., ``- `src/module/file.ts` — reason``), enforced deterministically by `validate_draft.mjs` (no bare paths, no numbered lists, no fenced code blocks, and no mixing greenfield escape hatches with file entries).
  - Fold mechanical schemas and file layouts into `Agent Guardrails: Mechanical Details & File Layouts (Not Required for Human Review)`.

## 3. Deterministic Gate Loop

After writing or editing `.cw/slices/<slice-id>/design.md`, run the validation gate (using the absolute path to `scripts/validate_draft.mjs` relative to this `SKILL.md`):

```sh
node "/path/to/cw-design/scripts/validate_draft.mjs" .cw/slices/<slice-id>/design.md
```

- On `exit 1`, fix every reported line-numbered issue and re-run until `exit 0`.
- Never present an unvalidated draft for human review.

## 4. Adversarial Design Review (Automatic Single-Shot Gate)

Immediately after `validate_draft.mjs` exits `0` on the draft—and **before** presenting the design to the human—run a single-shot, clean-context, read-only Adversarial Design Review:

1. **Resolve Optional Project Runner Config (`.cw/config.yaml`)**:
   ```sh
   node "/path/to/cw-design/scripts/resolve_config.mjs" <project_root>
   ```
   - `.cw/config.yaml` is optional project-level workflow runner config (distinct from user-level `cw-prefs`):
     ```yaml
     design:
       adversarial_review:
         command: ""   # Empty or file absent -> default to host read-only sub-agent
     build:
       verifier:
         command: ""   # Heterogeneous build verifier (overrides $CW_VERIFIER_CMD); empty -> $CW_VERIFIER_CMD or host read-only sub-agent
       post_finish:
         hooks: []     # Optional ordered shell commands run after finish_build.mjs locks completed (non-blocking)
       locked_paths: []
       test:
         shuffle_command: ""
       mutation:
         command: ""   # Optional diff-scoped mutation test command (e.g., Stryker / mutmut / cargo-mutants)
     ```
2. **Assemble Clean-Context Review Input**:
   - Load the prompt template at [assets/adversarial-reviewer.md](assets/adversarial-reviewer.md).
   - Provide **only**: the originating spec (if present), `slice.md` (if present), and `.cw/slices/<slice-id>/design.md`.
   - Enforce the guardrails in `assets/adversarial-reviewer.md`: **single pass only** (no multi-turn debate), **maximum 5 findings**, strictly classified as `🔴 Blocker` or `🟡 Tradeoff`, with **no style nitpicks or speculative abstractions**.
3. **Execute Reviewer (Default vs. External Override)**:
   - **Default** (`.cw/config.yaml` absent or `design.adversarial_review.command` is `""`): invoke a single fresh, clean-context, read-only sub-agent using the current host model.
   - **External Override** (`design.adversarial_review.command` is non-empty): pass the assembled prompt via **`stdin`** to the configured command and read its findings from **`stdout`**.
   - **Fallback (Harness Without Subagents)**: if neither an external command nor sub-agent invocation is available, re-read the allowed inputs fresh and apply the `assets/adversarial-reviewer.md` rubric in a single pass.
4. **Main-Agent Triage (Do Not Auto-Mutate Silently)**:
   - Evaluate each finding independently and prepare a concise **Adversarial Review Triage Table** (`# | Severity | Finding | Recommendation | Rationale`) marking each item `Accept` or `Reject` with a 1-sentence rationale (or note `"No blocking or trade-off findings."` if clean).
   - Present `design.md` and the Triage Table together in Section 5 so the human reviews both in one pass and makes a single decision.
   - **Single-Shot Discipline**: Do not loop the adversarial reviewer automatically on `Revise` rounds unless the human explicitly requests a re-review after a major structural pivot.

## 5. Human Review & Approval Lock

1. Share a clickable link to `.cw/slices/<slice-id>/design.md`.
2. Highlight the **3–5 most important human-review items** from visible sections (Core Rules, Product Edge Cases, Assumptions, Irreversible Trade-offs, and Blast Radius including any `🔴 Deleted` / `🔴 删除` items) in 3–5 plain whiteboard-style sentences (no jargon). Do not summarize collapsed Agent Guardrails.
3. Present the **Adversarial Review Triage Table** from Section 4 right alongside the summary (showing each finding, `🔴 Blocker` / `🟡 Tradeoff` severity, and your `Accept` / `Reject` recommendation with brief rationale).
4. Tell the developer they can **edit `design.md` directly on disk**, and offer the 3-action approval menu (mirroring `cw-build`):
   - **`Approve`**: lock `design.md` into `.cw/state.json` (step 5 below).
   - **`Explain`**: delegate to the standalone `dumb-it-down` skill (`skills/dumb-it-down/SKILL.md`) to translate `design.md` into plain language directly in chat (**strictly read-only** — never edit `design.md` or any workspace file), then remain at this approval gate awaiting `Approve`, `Explain`, or `Revise`.
   - **`Revise`**: apply human feedback and/or accepted triage findings to `.cw/slices/<slice-id>/design.md` in place, re-run `validate_draft.mjs`, summarize what changed, and return to this approval gate.
5. On **explicit human `Approve`** (never without explicit confirmation in chat):
   - Write `.cw/slices/<slice-id>/trace.json` (`schemaVersion: 1`) capturing the upper-half graph: `requirement` (`kind: "business"`, `R1..Rn`) and `design` (`kind: "rule" | "edge_case" | "tradeoff"`, `origin: "design"`, `D*`/`EC*`/`T*`) nodes linked via `realized_by`, `bounded_by`, and `constrained_by` edges.
   - Validate the trace graph and lock the design into `.cw/state.json`:

```sh
node "/path/to/cw-design/scripts/validate_design_trace.mjs" .cw/slices/<slice-id>/trace.json
node "/path/to/cw-design/scripts/approve_design.mjs" .cw/slices/<slice-id>/design.md
```

- `validate_design_trace.mjs` exits `0` with `{ ok: true, stats, warnings }` (listing any unlinked `design` nodes in `warnings` without blocking) or exits `1` with `{ ok: false, errors }` on schema, topology, or orphan-requirement violations.
- `approve_design.mjs` automatically derives `project` and `slice_id` from the path, re-validates on-disk `design.md` and sibling `trace.json` (including `slice` ID match), computes SHA-256, and atomically writes `.cw/state.json`.
- If revising an already-approved slice after explicit human approval of the edited draft, pass `--supersede` to bump `design.revision` while preserving downstream `cw-build` fields.
- **Anti-Escape Handoff Gate (防逃逸交接门禁)**:
  - **Never edit production or test code here**: Once `approve_design.mjs` locks `.cw/state.json`, `cw-design` ends immediately—never modify any source or test files directly.
  - **Explicit handoff required**:
    - If the developer only replied `Approved`: stop immediately and tell them `"Design is locked. Next step: run /cw-build."` (or in Chinese: `"设计已锁定，下一步请执行 /cw-build。"`).
    - If the developer also asked to start implementing in the same message: you **must** explicitly load and follow `skills/cw-build/SKILL.md` first—never skip the skill and code directly.
- *Gentle passive preference hook*: Do not interrupt normal handoffs; only if the developer gave an explicit reusable style/structure correction during this review, add one brief line at the end asking whether to remember it via `cw-prefs`.

## 6. Headless Mode Protocol (Outer-Loop Integration)

When an outer-loop orchestrator (such as `cw-loop`) explicitly activates headless mode in the prompt (e.g., `HEADLESS`, `HEADLESS MODE`, or `HEADLESS OVERRIDE`), follow this bounded protocol instead of pausing for terminal input (interactive mode in Section 5 remains unchanged):

1. **Draft & Validate**: Draft `.cw/slices/<slice-id>/design.md` and run `validate_draft.mjs` until `exit 0` (including strict Blast Radius backtick-wrapped repo-relative POSIX path validation).
2. **Single-Shot Adversarial Review & Triage**: Execute Section 4 once and produce the Adversarial Review Triage Table.
3. **Single-Round Blocker Digestion (At Most 1 Round)**:
   - If the triage table contains one or more `🔴 Blocker` findings explicitly recommended as `Accept`, revise `.cw/slices/<slice-id>/design.md` in place to resolve ONLY those accepted `🔴 Blocker` items and re-run `validate_draft.mjs` until `exit 0`.
   - Perform at most **1** automatic logic revision round (if the edit introduces Markdown or Blast Radius formatting errors, fix formatting until `validate_draft.mjs` exits `0` within the same round). Never re-run the adversarial reviewer, and never auto-digest `🟡 Tradeoff` or `Reject` items.
   - If all findings are `🟡 Tradeoff` or `Reject` (zero accepted `🔴 Blocker` items), perform **0** revision rounds and leave `design.md` untouched.
4. **Never Auto-Approve — Clean Exit**:
   - Output a concise summary with the clickable `design.md` link and the remaining `🟡 Tradeoff` / triage items for outer-loop human review, then **exit immediately**.
   - Never wait for interactive terminal confirmation, never write `trace.json`, and never call `validate_design_trace.mjs` or `approve_design.mjs`.
