# Design Standard

Write designs in plain, natural language using the developer's working language. Optimize for high-signal, scannable Markdown structures mapped to a human engineer's mental model rather than dense prose or bullet lists. Keep the visible human surface concise and proportional to the slice, and fold agent-only execution constraints into inline `<details>` blocks inside each section.

## Core Principles

- **Plain English, no jargon**: Avoid architecture buzzwords, filler adjectives, and abstract wrapper prose. Say what the code takes, does, returns, and rejects.
- **No cross-section repetition**: State each fact once in the section where it fits best. Do not repeat requirement-level business rules verbatim when they already live in an upstream spec.
- **Scale naturally with slice complexity**: A small slice can fit on half a page. Never pad a simple change to look thorough.
- **Align before drafting**: If requirements have clear ambiguity or a structural fork (for example, script-style vs. object-oriented), ask one short round of clarifying questions in chat before writing the draft. If the developer already supplied a rough sketch, expand directly on it.

Personal preferences in `policies/design.md` (via `personal-policy design`) add extra formatting or terminology preferences on top of this built-in standard.

## Mental Model → Markdown Presentation

Select the right Markdown/GFM visual primitive for each kind of information instead of defaulting to prose or bullet lists:

| Information / Mental Model | Preferred Markdown Primitive | Avoid / Forbid |
| --- | --- | --- |
| Usage & intuition | Annotated code block in target language | Prose describing how to call the API |
| Before / After changes | `diff` code block | Describing edits in natural language |
| Multi-component interaction / async flow | Mermaid `sequenceDiagram` | Forcing a generic `flowchart` |
| State machine / lifecycle / retries | Mermaid `stateDiagram-v2` (or state transition table) | Multi-bullet prose describing state changes |
| Multi-model relationships (3+ domain objects) | Mermaid `classDiagram` or `erDiagram` | Prose explaining object ownership/references |
| Simple single-component / linear API | Schema + Explicit `Input -> Output` Skeleton + Concrete Data Trace | Redundant linear `flowchart` |
| Rules, boundaries & edge cases | Compact Markdown `Table` (`Scenario / Condition \| Expected Behavior`) | Dense bullet lists (> 3 items) |
| Key trade-offs & implicit decisions | Decision `Table` + `> [!IMPORTANT]` callout (when critical) | Burying decisions inside method comments or prose |
| Agent-only guardrails / verbose payloads | Inline `<details><summary>Agent Guardrails: ...</summary></details>` block | Taxing human review with non-goals or defensive checklists |

## Five-Section Structure

Keep all five top-level `##` sections in order. Within each section, keep the **human sign-off surface** visible at the top and fold **agent-only guardrails** into a collapsed `<details><summary>Agent Guardrails: ... (Not Required for Human Review)</summary>` block at the bottom of that section:

1. **Goal & Scope**:
   - *Visible (Human)*: Put any **Open Decisions** needing the human's call right at the top, followed by 2–3 plain sentences stating what this slice delivers.
   - *Collapsed (`Agent Guardrails: Out of Scope / Non-Goals`)*: Explicit list of adjacent features, later tickets, and non-goals the implementing agent must **not** build.
2. **Usage**:
   - *Visible (Human)*: Show real, annotated CLI / API / UI call examples in the target language covering the happy path and the key observable failure path. Use a `diff` block when illustrating a Before / After change to an existing API or behavior.
3. **Sketch & Data**:
   - *Visible (Human)*:
     - **Conditional, purpose-fit Mermaid diagram**: Do **not** include a Mermaid diagram by default. Include one **only** when it adds structural clarity that code and text cannot easily convey — specifically for 3+ collaborating components (`sequenceDiagram`), non-linear state transitions or retry lifecycles (`stateDiagram-v2`), 3+ domain-object relationships (`classDiagram` / `erDiagram`), or multi-stage branching data transformations (`flowchart`). **Never** generate a linear diagram that merely restates `Usage`.
     - **Minimal external schema** *(when applicable)*: When a slice reads external configuration files (YAML/JSON) or external API input, include a minimal example schema right alongside the domain model when needed to understand the contract.
     - **Explicit `Input -> Output` Skeleton**: Show core classes, data structures, and public/core collaboration method signatures without method bodies. Every listed method **must** carry a concise one-line responsibility comment plus explicit **Input** type/shape and **Output** type/shape (or raised error) — never bare prose comments, method bodies, or premature `private` helpers.
     - **Concrete Data Trace (Mandatory)**: Walk **one real, concrete example** end-to-end (~8–15 lines) showing how actual data enters, transforms at each major step, and exits as the final output/artifact.
   - *Collapsed (`Agent Guardrails: Detailed Schemas, Templates & File Layouts`)*: Verbose JSON/YAML payload examples, prompt templates, and directory layouts needed for deterministic implementation.
4. **Rules & Edge Cases**:
   - *Visible (Human)*:
     - **Core Invariants (Max 3–5)**: Unconditional, absolute system laws that must **never** be violated regardless of state transitions (for example, *"A cancelled order must never be charged"* or *"Archived records must never be mutated in place"*). Do **not** repeat conditional requirement-level Business Rules verbatim here if they already live in an upstream spec.
     - **Product-Decision Edge Cases**: Compact contract table (`| Scenario / Condition | Expected Behavior |`, optional `Category` column when many rules exist) containing **only** externally observable edge cases passing the Edge Case Classifier below. If none exist beyond the spec, write: `None — all externally observable edge cases are already locked by the spec.`
   - *Collapsed (`Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist`)*: Exhaustive checklist of internal defensive edge cases the implementing agent must handle and cover with automated tests (crash safety, atomic temp-file writes + rename, process cleanup on timeout, malformed YAML/JSON guards, empty/nil sanitization, resource teardown).
5. **Trade-offs**:
   - *Visible (Human)*:
     - **One-Way Door Trade-offs**: Compact decision table (`| Decision | Chosen | Alternative | Rationale / Cost |`) containing **only** decisions passing the 4-item One-Way Door Whitelist below. Use `> [!IMPORTANT]` for irreversible or high-risk invariants when critical.
     - **Surfaced Pre-Assumptions**: Any prerequisite mechanism the agent had to choose because the spec stated a goal without locking the mechanism, using the exact 1-line format below.
     - **Anti-Completion-Bias Rule**: If no One-Way Door trade-offs or pre-assumptions exist, explicitly write: `None — all decisions in this slice are reversible and fully specified.` Never fabricate minor choices to fill the table.
   - *Collapsed (`Agent Guardrails: Reversible / Local Implementation Choices`)*: Tactical, easily reversible engineering choices outside the One-Way Door whitelist (internal helper naming, internal data structures, local library helper choices).

## Mechanical Classification Rules

Apply these four litmus tests mechanically instead of guessing what is "important":

### A. Edge Case Classifier (Product-Decision vs. Technical-Defensive)
- **Litmus Test**: *"If this edge case is handled differently, does the external caller or user observe a different result (return value, exit code, persisted state, error policy, or default value)?"*
  - **YES → Product-Decision Edge Case** (visible in `Rules & Edge Cases`). Includes default values and failure-continuation policies (e.g., skip vs. abort batch).
  - **NO → Technical-Defensive Edge Case** (collapsed under `Agent Guardrails` in `Rules & Edge Cases`). Implement and test automatically without taxing human review.

### B. Trade-off Classifier (One-Way Door vs. Reversible Local Choice)
- **Whitelist** — **only** these 4 categories may appear in the visible `Trade-offs` table:
  1. **Persisted data formats or storage layouts** (DB schemas, on-disk JSON/file layouts that later slices or resume logic depend on).
  2. **External CLI / API / config contracts** (flags, exit codes, config schemas).
  3. **New external dependencies or runtime constraints** (packages, binaries, OS/runtime version requirements).
  4. **Cross-module architectural boundaries** (e.g., subprocess isolation vs. in-process execution, public interfaces shared across slices).
- **Everything else → Reversible / Local Implementation Choice** (collapsed under `Agent Guardrails` in `Trade-offs`).
- **Mandatory Escape Hatch**: Writing `None — all decisions in this slice are reversible and fully specified.` is preferred and rewarded over padding the table with trivial trade-offs.

### C. Pre-Assumption Surfacing Rule
- **Litmus Test**: *"Did the spec/ticket state a goal where 2 or more viable prerequisite mechanisms exist, and the spec did not explicitly choose one?"*
- **Rule**: Never silently pick a prerequisite. Surface it visibly in `Trade-offs` using this exact one-line format:
  - `Assumption: Defaulted to <Choice A> over <Choice B>; if wrong, consequence is <Concrete Impact>.`

### D. Skeleton & Concrete Data Trace Rule
- Every class/method in the `Sketch & Data` skeleton must show `Input -> Output` explicitly (not prose-only comments).
- The **Concrete Data Trace** must use real example values (for example, `"order-42"`, `status: :pending`, concrete strings/hashes), never abstract placeholders like `<input>` or `<object>`.

## Progressive Disclosure

- Keep the visible human sign-off surface scannable within **~1.5 screens**.
- Fold agent-only constraints, defensive test checklists, reversible local choices, and verbose schemas/payloads into inline `<details><summary>Agent Guardrails: ... (Not Required for Human Review)</summary></details>` blocks inside their respective sections. Collapsed `Agent Guardrails` blocks remain **binding parts of the Approved Design** for implementation and verification.

## Mermaid Syntax Rules

- For `flowchart` and `stateDiagram-v2` nodes, always use prefixed `snake_case` node IDs (for example, `step_call`, `state_idle`, `n1`) and wrap display labels in double quotes (for example, `step_call["Importer#call"]`) so method names, symbols (`#`, `:`, `()`), and reserved keywords (`call`, `end`, `class`, `click`, `style`, `subgraph`) render safely.
- For `sequenceDiagram`, `classDiagram`, and `erDiagram`, follow standard Mermaid syntax for participants, class names, and entity names (quoting display labels or messages only when special characters require it).

## Explicitly Prohibited

- No method body implementations or premature `private` helpers in `Sketch & Data`.
- No redundant linear Mermaid diagrams that merely restate the `Usage` call sequence.
- No dense multi-sentence bullet lists (> 3 items) where a contract or decision table fits.
- No abstract placeholders (`<input>`, `<object>`) in the Concrete Data Trace.
- No fabricated minor trade-offs to avoid writing the `None — ...` escape hatch.
