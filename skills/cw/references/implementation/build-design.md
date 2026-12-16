# Build Design (Standalone As-Built Design)

Keep `versions/vN/vN.md` (the **Approved Design**) immutable for Independent Verification. When the verified implementation introduces internal structure beyond the Approved Design, produce a complete, standalone as-built design (`build-design.md`) by merging the full `Approved Design` (`versions/vN/vN.md`) with the verified structural delta, verification coverage matrix, and current source facts. Readers (such as PR or Code Reviewers) must be able to understand the full design from `build-design.md` alone without opening `vN.md`.

## When to generate or update

- **Trigger timing**: Run only **after** Independent Verification returns `conformant` and **before** presenting [Verified Implementation Review](../implementation-workflow.md#verified-implementation-review). Never write `build-design.md` during Implementation or TDD.
- **Status check**: During Verified Developer Review (`verification / record_completion`), `comprehension-artifacts status` reports `build_design` as `pending`, `stale`, or `current` so you can tell whether `build-design.md` still needs to be generated, refreshed, or removed. (`pending` does not block `finish` when there is no structural delta.)
- **On-demand (prevent redundancy)**:
  - Generate `.comprehension-workflow/implementation-slices/<slice-id>/build-design.md` only when the verified implementation has a **structural delta** from the Approved Design (new internal classes or modules, or a changed core collaboration chain or interface).
  - If the implementation matches the Approved Design with no structural delta, do **not** create `build-design.md`; instead, note `Build Design: No structural delta from Approved Design` in Verified Review.
- **After `refine`**:
  - If a refinement re-verification returns `conformant` and still has a structural delta, overwrite the same `build-design.md` and refresh its `Source Commit` SHA.
  - If the refinement eliminated the structural delta so the code now matches the Approved Design, delete any existing `build-design.md` on disk and note `Build Design: No structural delta from Approved Design` in Verified Review.

## Factual grounding

Before writing or updating `build-design.md`, **re-read the actual source files at the final verified `git_commit`**, along with the active `requirements/<n>.json`, `test-plans/<n>.json`, and conformant `verification/<n>.json`. Never rely on conversation memory for class names, module names, method signatures, or test coverage.

## Format and granularity

Base `build-design.md` on the full text of the active **Approved Design** (`versions/vN/vN.md`), merged with the verified implementation/refinement state and following the [Design Standard](../design/standard.md):

1. **Metadata header**:
   - `Approved Design`: `<version>` (for example, `v1`)
   - `Source Commit`: `<full git_commit SHA>`
2. **`## Structural Delta`** *(immediately after the metadata header)*:
   - Use a status-badged table (`| Component | Status | Responsibility | Delta Rationale |`) with GFM badges: `🟢 As Designed`, `🔵 Added`, `🟡 Modified`, `🔴 Removed`, incorporating `structural_decisions` from `implementation/<n>.json` so reviewers can spot the mental-model delta at a glance.
   - Immediately below the table, include a compact ```` ```diff ```` block comparing the as-built public/core skeleton against `versions/vN/vN.md`.
3. **`## Verification & Coverage`** *(immediately after `## Structural Delta`)*:
   - Present a 1:1 contract matrix (`| Requirement / Rule | Status | Test Evidence / Gap |`) mapping every extracted Behavioral Requirement (`BR-*`) — covering `Core Invariants`, `Product-Decision Edge Cases`, and `Agent Guardrails: Technical-Defensive Edge Cases` — to actual verification evidence:
     - `✅ Tested` — exact spec file + test case name (or line/check reference)
     - `⚠️ Not Tested` — explicit `gap.reason` + `planned_check` / residual risk
4. **Full `Approved Design` body sections (updated to the as-built state)**:
   - **`## Goal & Scope`**, **`## Usage`**, and **`## Rules & Edge Cases`**: **Preserve the full `Approved Design` text verbatim** (unless implementation or refinement genuinely changed a rule). **Never abbreviate, summarize, or omit unchanged sections.** Wrap unchanged sections inside `<details><summary>Unchanged from Approved Design (vN)</summary>...</details>` so reviewers scan the delta and coverage matrix first and expand unchanged sections on demand.
   - **`## Sketch & Data`**: Keep or synchronize the external input/configuration example schemas to match the final verified implementation, and update all of the following to reflect the actual state at the final verified `git_commit`:
     - **Conditional, purpose-fit Mermaid diagram**: Include or update a Mermaid diagram only when the as-built structure warrants it (2+ collaborating components → `sequenceDiagram`, non-linear state transitions → `stateDiagram-v2`, 3+ domain objects → `classDiagram`/`erDiagram`, or branching multi-stage flow → `flowchart`; omit redundant linear diagrams). Follow [Design Standard](../design/standard.md#mermaid-syntax-rules) — prefixed `snake_case` node IDs and double-quoted display labels for `flowchart` / `stateDiagram-v2`, and standard Mermaid syntax for `sequenceDiagram` / `classDiagram` / `erDiagram`.
     - **Class/module skeleton & Concrete Data Trace**: Show **only** public and core collaboration method signatures (including newly added or split internal collaborator class methods) with a concise one-line responsibility comment plus explicit `Input -> Output` shape per method, and keep the `Concrete Data Trace` synced with the verified implementation. Never include `private` helpers or method bodies.
     - **Primary file layout**: Update the file layout to include all newly added or split source files as well as `spec/acceptance/` and `spec/unit/` test files.
   - **`## Trade-offs`**: Preserve the original text verbatim (folded inside `<details>` if unchanged), and append rows to the decision table for any new architectural trade-offs or implicit behavioral decisions introduced during implementation.

## Chat presentation

In the Verified Implementation Review reply, show only a brief summary of the structural delta, the coverage count (`Tested: X/Y; Gaps/Not Tested: Z`), and a clickable link to `build-design.md` (or `Build Design: No structural delta from Approved Design` when omitted). Do not paste the full `build-design.md` inline in chat.
