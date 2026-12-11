# Build Design (As-Built Snapshot)

Keep `versions/vN/vN.md` (the **Approved Design**) immutable for Independent Verification. When the verified implementation introduces internal structure beyond the Approved Design, produce a compact as-built snapshot (`build-design.md`) to close the mental-model gap during Verified Review and team Code Review.

## When to generate or update

- **Trigger timing**: Run only **after** Independent Verification returns `conformant` and **before** presenting [Verified Implementation Review](../implementation-workflow.md#verified-implementation-review). Never write `build-design.md` during Implementation or TDD.
- **On-demand (prevent redundancy)**:
  - Generate `.comprehension-workflow/implementation-slices/<slice-id>/build-design.md` only when the verified implementation has a **structural delta** from the Approved Design (new internal classes or modules, or a changed core collaboration chain or interface).
  - If the implementation matches the Approved Design with no structural delta, do **not** create `build-design.md`; instead, note `Build Design: No structural delta from Approved Design` in Verified Review.
- **After `refine`**:
  - If a refinement re-verification returns `conformant` and still has a structural delta, overwrite the same `build-design.md` and refresh its `Source Commit` SHA.
  - If the refinement eliminated the structural delta so the code now matches the Approved Design, delete any existing `build-design.md` on disk and note `Build Design: No structural delta from Approved Design` in Verified Review.

## Factual grounding

Before writing or updating `build-design.md`, **re-read the actual source files at the final verified `git_commit`**. Never rely on conversation memory for class names, module names, or method signatures.

## Format and granularity

Match the conciseness and scale of the [Design Standard](../design/standard.md):

- **Metadata header**:
  - `Approved Design`: `<version>` (for example, `v1`)
  - `Source Commit`: `<full git_commit SHA>`
- **Structural Delta**: A concise table listing each added or adjusted internal class/module, its one-line responsibility, and why it was split (incorporating `structural_decisions` from `implementation/<n>.json`).
- **Updated Sketch & Data**:
  - An updated Mermaid collaboration diagram following the Mermaid syntax rules in [Design Standard](../design/standard.md#mermaid-syntax-rules): prefixed `snake_case` node IDs (never bare reserved keywords such as `call`, `end`, `class`, `click`, `style`, `subgraph`) and double-quoted display labels (for example, `step_call["ContactImporter#call"]`).
  - A compact class/module skeleton showing **only** public and core collaboration method signatures. Never include private helpers or method bodies.

## Chat presentation

In the Verified Implementation Review reply, show only a brief summary of the structural delta and a clickable link to `build-design.md` (or `Build Design: No structural delta from Approved Design` when omitted). Do not paste the full `build-design.md` inline in chat.
