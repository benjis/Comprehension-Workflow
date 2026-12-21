---
name: cw-design
description: Standalone Comprehension Workflow Design skill. Collaboratively align on requirements, draft a high-signal Markdown design at .cw/slices/<slice-id>/design.md, validate it with deterministic Node.js gates, and lock approval into .cw/state.json.
---

# `cw-design` — Standalone Design Skill

Drive interactive design alignment and drafting in natural language, backed by two zero-dependency Node.js gate scripts (`scripts/validate_draft.mjs` and `scripts/approve_design.mjs`). Never create, switch, or commit Git branches in this skill — branch management belongs to `cw-build`.

## 1. Entry & Context

1. Pick a short kebab-case `<slice-id>` (matching `/^[a-z0-9]+(?:-[a-z0-9]+)*$/`). Drafts live at `.cw/slices/<slice-id>/design.md` and are edited in place across review rounds.
2. Check for an optional personal design learnings file:
   - If `$CW_LEARNINGS_DIR` is set, read `$CW_LEARNINGS_DIR/design.md` if it exists.
   - Otherwise, read `~/.config/cw/learnings/design.md` if it exists.
   - If no learnings file exists, proceed silently with the built-in standard below.
3. Read relevant repository context. If material ambiguity or structural forks exist, ask **one short round of clarifying questions** before drafting. If the developer already provided a rough sketch, build directly on it.

## 2. Design Standard

Write in plain, natural language matching the developer's working language. Keep the visible human review surface scannable (~1.5 screens) and fold agent-only execution details into inline `<details><summary>Agent Guardrails: ... (Not Required for Human Review)</summary></details>` blocks. Collapsed `Agent Guardrails` remain binding during implementation.

### Plain-Language Standard (Comprehension First)

Write visible sections as if explaining the design to a teammate at a whiteboard. If a paragraph feels denser or harder to read than the code itself, rewrite it simpler before validating.

- **Use Subject → Action → Outcome**: State who does what, and what happens when it fails. Prefer short, active sentences (one idea per sentence) over multi-clause walls of text.
- **Describe concrete behavior, not abstract nouns**: Avoid jargon soup and noun-stacking in visible prose (e.g., *"orchestrate"*, *"leverage"*, *"invariant enforcement"*, *"decoupled deterministic persistence"*).
- **Push implementation jargon into `Agent Guardrails`**: In visible sections, explain the *human-visible protection or behavior*; keep low-level mechanism names (e.g., SHA-256, optimistic locking, symlink traversal) inside collapsed `Agent Guardrails` unless the developer must decide on them.
- **Calibration examples**:
  - ❌ *"Enforce state integrity via optimistic concurrency control and atomic persistence."*
  - ✅ *"Before saving, check if the file changed on disk; if it did, stop and ask the user to review again instead of overwriting their edits."*
  - ❌ *"Decouple cross-slice orchestration through a schema-versioned contract boundary."*
  - ✅ *"Each skill runs on its own and only shares `.cw/state.json` to pass the active slice and commit ID to the next step."*


### Required Five-Section Structure (Bilingual)

Use the template at [assets/design-draft.md](assets/design-draft.md) and keep all 5 top-level `##` sections in exact order (English or Chinese):

| Top-Level Section (Ordered, Mandatory) | Mandatory Subsections (Gate-Enforced) | Conditional Subsections (Prompt-Guided Only) |
| --- | --- | --- |
| `## Goal & Scope` / `## 目标与范围` | — | — |
| `## Usage` / `## 用法` | — | — |
| `## Architecture & Data` / `## 架构与数据` | `### Blast Radius` / `### 影响范围` | — |
| `## Rules & Edge Cases` / `## 规则与边界情况` | `### Core Rules` / `### 核心规则`, `### Product Edge Cases` / `### 业务边界情况` | `### Security & Permissions` / `### 安全与权限` |
| `## Assumptions & Trade-offs` / `## 假设与权衡` | `### Assumptions` / `### 假设`, `### Irreversible Trade-offs` / `### 不可逆权衡` | `### Migration & Rollback` / `### 迁移与回滚` |

### Section Authoring Rules

- **Goal & Scope**: Put any **Open Decisions** at the top, followed by 2–3 plain sentences. Fold Non-Goals into `Agent Guardrails`.
- **Usage**: Show annotated happy path and key failure path in the target language (include concrete rendered terminal output for CLI slices).
- **Architecture & Data**:
  - Present the **Core Domain & Collaboration Skeleton** first (public/core signatures only — no method bodies or private helpers; each method has a 1-line responsibility plus separate `Input:` and `Output:` lines with concrete domain-realistic values, never `<input>`/`<object>`/`<value>`).
  - Include **Blast Radius / 影响范围** listing every existing repo file, module, config, or external state/service touched or called (or `None — greenfield ...` / `无 — ...`).
  - Only add a Mermaid diagram after the skeleton when warranted (3+ collaborating components, non-linear states, or 3+ models); quote labels with `#` or `()` and avoid reserved node IDs (`end`, `class`, `click`, `style`, `subgraph`).
- **Rules & Edge Cases**:
  - **Core Rules** (3–5 unconditional laws that must never be violated).
  - **Product Edge Cases** (compact table of edge cases where two reasonable engineers/PMs could disagree, not already shown in `Usage`; or `None — ...` / `无 — ...`).
  - **Conditional `Security & Permissions` / `安全与权限`**: Include visibly here ONLY when the slice involves auth, credentials, user privacy, or permission boundaries. **Never** hide security boundaries inside `Agent Guardrails`. Omit when not applicable.
  - Fold defensive input/parsing/crash checks into `Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist`.
- **Assumptions & Trade-offs**:
  - **Assumptions**: 3-column table (`Assumption | Alternative | Impact if Wrong`) or `None — ...` / `无 — ...`.
  - **Irreversible Trade-offs**: 4-column table restricted to persisted schemas/layouts, external contracts, new runtime dependencies, or cross-module boundaries (or `None — ...` / `无 — ...`).
  - **Conditional `Migration & Rollback` / `迁移与回滚`**: Include visibly here ONLY when the slice involves destructive data/schema changes or irreversible state modifications. Omit when not applicable.

## 3. Deterministic Gate Loop

After writing or editing `.cw/slices/<slice-id>/design.md`, run the validation gate (using the absolute path to `scripts/validate_draft.mjs` relative to this `SKILL.md`):

```sh
node "/path/to/cw-design/scripts/validate_draft.mjs" .cw/slices/<slice-id>/design.md
```

- On `exit 1`, fix every reported line-numbered issue and re-run until `exit 0`.
- Never present an unvalidated draft for human review.

## 4. Human Review & Approval Lock

1. Share a clickable link to `.cw/slices/<slice-id>/design.md`.
2. Highlight the **3–5 most important human-review items** from visible sections (Blast Radius, Core Rules, Product Edge Cases, Assumptions, Irreversible Trade-offs, Open Decisions) in 3–5 plain whiteboard-style sentences (no jargon). Do not summarize collapsed Agent Guardrails.
3. Tell the developer they can **edit `design.md` directly on disk**, then reply **Approve** or give **Feedback**.
4. On **Feedback**: edit `.cw/slices/<slice-id>/design.md` in place, re-run `validate_draft.mjs`, summarize what changed, and ask for review again.
5. On **explicit human Approve** (never without explicit confirmation in chat): lock the design into `.cw/state.json`:

```sh
node "/path/to/cw-design/scripts/approve_design.mjs" .cw/slices/<slice-id>/design.md
```

- `approve_design.mjs` automatically derives `project` and `slice_id` from the path, re-validates on-disk bytes (capturing any manual edits), computes SHA-256, and atomically writes `.cw/state.json`.
- If revising an already-approved slice after explicit human approval of the edited draft, pass `--supersede` to bump `design.revision` while preserving downstream `cw-build` fields.
- *Gentle passive learning hook*: Do not interrupt normal handoffs; only if the developer gave an explicit reusable style/structure correction during this review, add one brief line at the end asking whether to remember it via `cw-learn`.
