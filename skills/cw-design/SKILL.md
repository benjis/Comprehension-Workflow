---
name: cw-design
description: Standalone Comprehension Workflow design skill. Drives natural-language alignment, five-section design drafting, multi-turn review, deterministic draft validation, and SHA-256 approval locking into .cw/state.json.
---

# `cw-design` — Standalone Design Skill

Draft, validate, review, and lock an implementation design at `.cw/slices/<slice-id>/design.md` before any coding starts. This skill is strictly read-only on Git: never create branches, switch branches, or commit files.

## 1. Context & Optional Personal Policy

1. Determine a lowercase kebab-case `<slice-id>` (matching `/\A[a-z0-9]+(?:-[a-z0-9]+)*\z/`).
2. Read the relevant repository files and user request.
3. Check for personal design preferences (skip silently if missing):
   - Use `$CW_PERSONAL_POLICY_DIR/policies/design.md` if `CW_PERSONAL_POLICY_DIR` is set.
   - Otherwise check `~/.config/comprehension-workflow/policies/design.md`.
   - Apply formatting/depth preferences from that file unless they conflict with explicit user requirements.

## 2. Align Before Drafting

If requirements contain material ambiguity or a structural fork (such as storage boundaries, API contracts, or procedural vs. object-oriented design), ask **1 short round of clarifying questions** in chat before drafting. If the user already provided a rough sketch, build directly on it.

## 3. Drafting Standard (Five-Section Structure)

Use [assets/design-draft.md](assets/design-draft.md) as the scaffold and keep all five top-level `##` sections in exact order. Use the developer's working language for prose.

| Information / Mental Model | Preferred Markdown Primitive |
| --- | --- |
| Usage & happy/failure intuition | Annotated code block in target language (with rendered CLI output when applicable) |
| Before / After changes | `diff` code block |
| Multi-component interaction / async flow | Mermaid `sequenceDiagram` |
| State machine / lifecycle / retries | Mermaid `stateDiagram-v2` |
| Multi-model relationships (3+ domain objects) | Mermaid `classDiagram` or `erDiagram` |
| Rules, boundaries & edge cases | Compact Markdown `Table` (`Scenario / Condition \| Expected Behavior`) |
| Key assumptions & trade-offs | Structured `Table` + `> [!IMPORTANT]` callout when critical |
| Agent-only guardrails / verbose schemas | Inline `<details><summary>Agent Guardrails: ...</summary></details>` block |

### Human–AI Routing Rule (Top-Level Triage)

Route every design item using these three questions in order:

1. **Multiple valid business or product answers?** (ambiguous requirements, product policy, user-facing states) → **Visible (Human Review)**.
2. **One-way door, external contract, or irreversible/cost-bearing boundary?** (public CLI/API/schema, irreversible migration, external billing/email side-effects) → **Visible (Human Review)**.
3. **Industry-standard engineering hygiene, implementation-level security, or framework boilerplate?** (atomic temp-file writes, SQL parameterization, resource cleanup, defensive nil checks) → **Collapsed (`Agent Guardrails`)**.

### Five Required Sections

1. **`## Goal & Scope`**: Optional **Open Decisions** at the top, followed by 2–3 plain sentences stating what this slice delivers. Fold non-goals into `<details>Agent Guardrails: Out of Scope / Non-Goals</details>`.
2. **`## Usage`**: Real, annotated invocation examples covering the happy path and key observable failure path. For CLI/terminal slices, include rendered output.
3. **`## Sketch & Data`**:
   - Core Domain & Collaboration Skeleton *before* any diagram (no method bodies or premature private helpers). Include a 1-line responsibility comment plus separate `Input:` and `Output:` lines with semantic meaning and concrete domain-realistic example values (never `<input>`, `<object>`, `<value>`, `TBD`, or `TODO`).
   - Required human-reviewed **`### Existing Touchpoints & Dependencies`**: List existing repo files/modules modified or called plus external services/APIs/state files this slice depends on. If completely greenfield with no touchpoints or external dependencies, write `None — greenfield` (or `None — ...`).
   - Optional Mermaid diagram *after* the skeleton only when warranted (3+ collaborating components, non-linear states, or 3+ domain objects). In `flowchart` and `stateDiagram-v2`, use prefixed `snake_case` IDs and double-quote labels containing `#` or `()` (never bare reserved IDs `end`, `class`, `click`, `style`, `subgraph`).
   - Fold verbose payload schemas/templates/file layouts into `<details>Agent Guardrails: Detailed Schemas, Templates & File Layouts</details>`.
4. **`## Rules & Edge Cases`**:
   - **`### Core Invariants (Max 3–5)`**: Unconditional laws that must never be violated.
   - **`### Product-Decision Edge Cases`**: Compact table containing only edge cases passing the **Reasonable Disagreement Test** (and not already shown in `Usage`). Escape hatch: `None — all externally observable edge cases are already locked by the spec.`
   - **Conditional Security / Permission Boundaries**: When a slice touches auth, credentials, data privacy, or privilege boundaries, surface the explicit contract visibly under `## Rules & Edge Cases` (Human Content) — never buried inside `<details> Agent Guardrails`. Omit completely when inapplicable (no boilerplate).
   - Fold negative defensive checks (invalid required inputs, malformed syntax, obvious optional fallbacks, resource cleanup) into `<details>Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist</details>`.
5. **`## Assumptions & Trade-offs`**:
   - **`### Assumptions`**: 3-column table (`| Assumption (Defaulted To) | Alternative Considered | Impact if Wrong |`). Escape hatch: `None — all prerequisites are explicitly locked by the spec.`
   - **`### One-Way Door Trade-offs`**: Only decisions in the 4-item whitelist: (1) persisted data formats/storage layouts, (2) external interface/CLI/config contracts, (3) new external dependencies/runtime constraints, (4) cross-module architectural boundaries. Escape hatch: `None — all decisions in this slice are reversible and fully specified.`
   - **Conditional Migration / Rollback**: When a slice introduces breaking data/schema changes or irreversible state mutations, include a concrete migration and rollback path visibly under `### One-Way Door Trade-offs`. Omit completely when inapplicable (no boilerplate).
   - Fold tactical, reversible choices into `<details>Agent Guardrails: Reversible / Local Implementation Choices</details>`.

## 4. Deterministic Gate Loop

Write the draft to `.cw/slices/<slice-id>/design.md` (single mutable file — edit in place during revisions), then run:

```sh
ruby "<skill-dir>/scripts/validate_draft.rb" \
  ".cw/slices/<slice-id>/design.md" --project "<project-root>"
```

- On `exit 1`, fix every numbered line-level diagnostic reported on stderr and re-run until `exit 0`.
- Do **not** present the draft for human approval until `validate_draft.rb` exits `0`.

## 5. Human Review Loop

1. Share the clickable path to `.cw/slices/<slice-id>/design.md`.
2. Highlight the **3–5 most important human-review items** from visible sections (Assumptions, One-Way Door Trade-offs, Core Invariants, Product-Decision Edge Cases, Existing Touchpoints & Dependencies, Open Decisions, and any conditional Security or Migration/Rollback contract). Do **not** summarize collapsed `Agent Guardrails` blocks.
3. Tell the developer they can edit `design.md` directly on disk and reply to **Approve** or give **Feedback**.
4. On feedback, edit `.cw/slices/<slice-id>/design.md` in place, re-run `validate_draft.rb`, summarize what changed in 2–3 sentences, and present again.

## 6. Approval Lock (`.cw/state.json`)

Only after an **explicit human approval** in chat, run:

```sh
ruby "<skill-dir>/scripts/approve_design.rb" \
  --project "<project-root>" \
  --slice "<slice-id>" \
  --draft ".cw/slices/<slice-id>/design.md" \
  --goal "<1-line slice goal>" \
  --response "<human approval text>"
```

- `approve_design.rb` re-validates `design.md`, hashes its exact on-disk bytes (capturing any manual edits), and atomically locks it into `.cw/state.json` (`schema_version: 1`).
- If the slice is already approved with a **different** SHA-256 and the user explicitly approved a revised design, re-run with `--supersede` to bump `design.revision`.
- Report the locked `design.sha256` and `design.revision`, then stop — implementation belongs to `cw-build`.
