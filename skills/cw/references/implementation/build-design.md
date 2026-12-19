# Build Design (Standalone As-Built Design)

Keep `versions/vN/vN.md` (the **Approved Design**) immutable for Independent Verification. After every `conformant` Independent Verification, unconditionally produce a complete, standalone as-built design (`build-design.md`) by merging the full `Approved Design` (`versions/vN/vN.md`) with the verified `Source Commit`, `Structural Delta` (if any), `Verification & Coverage` matrix, and current source facts. Readers (such as PR or Code Reviewers) must be able to understand the full design and test coverage from `build-design.md` alone without opening `vN.md`.

## When to generate or update

- **Trigger timing**: Run **unconditionally** after Independent Verification returns `conformant` and **before** presenting [Verified Implementation Review](../implementation-workflow.md#verified-implementation-review). Never write `build-design.md` during Implementation or TDD.
- **Status check & completion gate**: During Verified Developer Review (`verification / record_completion`), `comprehension-artifacts status` reports `build_design` as `pending`, `stale`, or `current`. Saving `completion.json` requires `build-design.md` to exist and have a `current` `Source Commit` matching the final verified `git_commit`.
- **Mandatory final artifact**:
  - Always generate `.comprehension-workflow/implementation-slices/<slice-id>/build-design.md` once verification is `conformant`, even when there is no structural delta from the Approved Design.
  - When there is no structural delta, state `None — implementation matches Approved Design (vN) with no structural delta.` under `## Structural Delta`, and still populate the metadata header (`Source Commit`), `## Verification & Coverage` matrix, and folded Approved Design sections.
- **After `refine`**:
  - Whenever a refinement re-verification returns `conformant`, always overwrite `build-design.md` to refresh its `Source Commit` SHA, `## Structural Delta`, and `## Verification & Coverage` matrix.

## Factual grounding

Before writing or updating `build-design.md`, **re-read the actual source files at the final verified `git_commit`**, along with the active `requirements/<n>.json`, `test-plans/<n>.json`, and conformant `verification/<n>.json`. Never rely on conversation memory for class names, module names, method signatures, or test coverage.

## Format and granularity

Base `build-design.md` on the full text of the active **Approved Design** (`versions/vN/vN.md`), merged with the verified implementation/refinement state and following the [Design Standard](../design/standard.md):

1. **Metadata header**:
   - `Approved Design`: `<version>` (for example, `v1`)
   - `Source Commit`: `<full git_commit SHA>`
2. **`## Structural Delta`** *(immediately after the metadata header)*:
   - If the implementation introduced structural changes, use a status-badged table (`| Component | Status | Responsibility | Delta Rationale |`) with GFM badges: `🟢 As Designed`, `🔵 Added`, `🟡 Modified`, `🔴 Removed`, incorporating `structural_decisions` from `implementation/<n>.json`, followed by a compact ```` ```diff ```` block comparing the as-built public/core skeleton against `versions/vN/vN.md`.
   - If there is no structural delta, write `None — implementation matches Approved Design (vN) with no structural delta.`
3. **`## Verification & Coverage`** *(immediately after `## Structural Delta`)*:
   - Present a 1:1 contract matrix (`| Requirement / Rule | Status | Test Evidence / Gap |`) mapping every extracted Behavioral Requirement (`BR-*`) — covering `Core Invariants`, `Product-Decision Edge Cases`, and `Agent Guardrails: Technical-Defensive Edge Cases` — to actual verification evidence:
     - `✅ Tested` — exact spec file + test case name (or line/check reference)
     - `⚠️ Not Tested` — explicit `gap.reason` + `planned_check` / residual risk
4. **Full `Approved Design` body sections (updated to the as-built state)**:
   - **`## Goal & Scope`**, **`## Usage`**, and **`## Rules & Edge Cases`**: **Preserve the full `Approved Design` text verbatim** (unless implementation or refinement genuinely changed a rule). **Never abbreviate, summarize, or omit unchanged sections.** Wrap unchanged sections inside `<details><summary>Unchanged from Approved Design (vN)</summary>...</details>` so reviewers scan the delta and coverage matrix first and expand unchanged sections on demand.
   - **`## Sketch & Data`**: Keep or synchronize any external input/configuration example schemas to match the final verified implementation, and update all of the following in order to reflect the actual state at the final verified `git_commit`:
     - **Class/module skeleton (first)**: Show **only** public and core collaboration method signatures (including newly added or split internal collaborator class methods) with a concise one-line responsibility comment plus separate `Input:` and `Output:` lines (semantic meaning + concrete example values at entry/transformation/exit boundaries). Never include `private` helpers or method bodies.
     - **Conditional, purpose-fit Mermaid diagram (second)**: Include or update a Mermaid diagram only when the as-built structure warrants it (3+ collaborating components → `sequenceDiagram`, non-linear state transitions → `stateDiagram-v2`, 3+ domain objects → `classDiagram`/`erDiagram`, or branching multi-stage flow → `flowchart`; omit redundant linear diagrams). Follow [Design Standard](../design/standard.md#mermaid-syntax-rules) — prefixed `snake_case` node IDs and double-quoted display labels for `flowchart` / `stateDiagram-v2`, and standard Mermaid syntax for `sequenceDiagram` / `classDiagram` / `erDiagram`.
     - **Primary file layout**: Update the file layout to include all newly added or split source files as well as `spec/acceptance/` and `spec/unit/` test files.
   - **`## Assumptions & Trade-offs`**: Preserve the original text verbatim (folded inside `<details>` if unchanged), and append rows to the tables for any new assumptions or architectural trade-offs introduced during implementation.

## Persisting to Repository Docs (On Finish)

Process artifacts under `.comprehension-workflow/` stay Git-ignored by default so raw logs, JSON records, and draft iterations do not clutter the repository. When the developer chooses **Finish**, offer an explicit option to export the final `build-design.md` into tracked repository documentation at `docs/designs/<slice-id>.md` so it can be reviewed and committed alongside the PR. Never write to `docs/designs/` without explicit developer confirmation.

## Chat presentation

In the Verified Implementation Review reply, show only a brief summary of the structural delta (or note `No structural delta from Approved Design`), the coverage count (`Tested: X/Y; Gaps/Not Tested: Z`), and a clickable link to `build-design.md`. Do not paste the full `build-design.md` inline in chat.
