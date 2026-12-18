# Design Standard

Write designs in plain, natural language using the developer's working language. Optimize for high-signal, scannable Markdown structures mapped to a human engineer's mental model rather than dense prose or bullet lists. Keep the visible human surface concise and proportional to the slice, and fold agent-only execution constraints into inline `<details>` blocks inside each section.

## Core Principles

- **Plain English, no jargon**: Avoid architecture buzzwords, filler adjectives, and abstract wrapper prose. Say what the code takes, does, returns, and rejects.
- **No cross-section repetition**: State each fact once in the section where it fits best. Do not repeat requirement-level business rules verbatim when they already live in an upstream spec.
- **Scale naturally with slice complexity**: A small slice can fit on half a page. Never pad a simple change to look thorough.
- **Align before drafting**: If requirements have clear ambiguity or a structural fork (for example, procedural vs. object-oriented), ask one short round of clarifying questions in chat before writing the draft. If the developer already supplied a rough sketch, expand directly on it.

Personal preferences in `policies/design.md` (via `personal-policy design`) add extra formatting or terminology preferences on top of this built-in standard.

## Mental Model → Markdown Presentation

Select the right Markdown/GFM visual primitive for each kind of information instead of defaulting to prose or bullet lists:

| Information / Mental Model | Preferred Markdown Primitive | Avoid / Forbid |
| --- | --- | --- |
| Usage & intuition | Annotated code block in target language | Prose describing how to invoke the interface |
| Before / After changes | `diff` code block | Describing edits in natural language |
| Multi-component interaction / async flow | Mermaid `sequenceDiagram` | Forcing a generic `flowchart` |
| State machine / lifecycle / retries | Mermaid `stateDiagram-v2` (or state transition table) | Multi-bullet prose describing state changes |
| Multi-model relationships (3+ domain objects) | Mermaid `classDiagram` or `erDiagram` | Prose explaining object ownership/references |
| Simple single-component / linear interface | Schema + Annotated `Input:` / `Output:` Skeleton only | Redundant linear `flowchart` |
| Rules, boundaries & edge cases | Compact Markdown `Table` (`Scenario / Condition \| Expected Behavior`) | Dense bullet lists (> 3 items) |
| Key assumptions & trade-offs | Structured `Table` + `> [!IMPORTANT]` callout (when critical) | Burying decisions inside method comments or prose |
| Agent-only guardrails / verbose payloads | Inline `<details><summary>Agent Guardrails: ...</summary></details>` block | Taxing human review with non-goals or defensive checklists |

## Five-Section Structure

Keep all five top-level `##` sections in order. Within each section, keep the **human sign-off surface** visible at the top and fold **agent-only guardrails** into a collapsed `<details><summary>Agent Guardrails: ... (Not Required for Human Review)</summary>` block at the bottom of that section:

1. **Goal & Scope**:
   - *Visible (Human)*: Put any **Open Decisions** needing the human's call right at the top, followed by 2–3 plain sentences stating what this slice delivers.
   - *Collapsed (`Agent Guardrails: Out of Scope / Non-Goals`)*: Explicit list of adjacent features, later tickets, and non-goals the implementing agent must **not** build.
2. **Usage**:
   - *Visible (Human)*: Show real, annotated invocation examples in the target language covering the happy path and the key observable failure path. Use a `diff` block when illustrating a Before / After change to an existing interface or behavior.
3. **Sketch & Data**:
   - *Visible (Human)* — present in this exact order:
     1. **Core Domain & Collaboration Skeleton**: Show core types/modules and public or core collaboration methods without method bodies or premature private helpers. For each method, include:
        - A concise one-line responsibility comment.
        - `Input:` and `Output:` on **separate lines**, each stating **semantic meaning** (what the value represents, not a bare primitive type) plus a **concrete, domain-realistic example value**.
        - *Anti-bloat guardrail*: Require concrete example values at data entry, transformation, and exit boundaries; do not repeat verbose nested dumps on trivial pass-through methods.
     2. **Minimal external schema** *(when applicable)*: When a slice reads external configuration or external interface payloads, include a minimal example schema right alongside the skeleton when needed to understand the contract.
     3. **Conditional, purpose-fit Mermaid diagram** *(after the skeleton)*: Do **not** include a diagram by default. Include one **only** when it adds structural clarity that code and text cannot easily convey — specifically for 3+ collaborating components (`sequenceDiagram`), non-linear state transitions or retry lifecycles (`stateDiagram-v2`), 3+ domain-object relationships (`classDiagram` / `erDiagram`), or multi-stage branching data transformations (`flowchart`). **Never** generate a linear diagram that merely restates `Usage`.
   - *Collapsed (`Agent Guardrails: Detailed Schemas, Templates & File Layouts`)*: Verbose payload examples, templates, and directory layouts needed for deterministic implementation.
4. **Rules & Edge Cases**:
   - *Visible (Human)*:
     - **Core Invariants (Max 3–5)**: Unconditional, absolute system laws that must **never** be violated regardless of state transitions (for example, *"A cancelled order must never be charged"* or *"Archived records must never be mutated in place"*). Do **not** repeat conditional requirement-level Business Rules verbatim here if they already live in an upstream spec.
     - **Product-Decision Edge Cases**: Compact contract table (`| Scenario / Condition | Expected Behavior |`, optional `Category` column when many rules exist) containing **only** edge cases passing the Reasonable Disagreement Test below (and not already demonstrated in `Usage`). If none exist beyond the spec, write: `None — all externally observable edge cases are already locked by the spec.`
   - *Collapsed (`Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist`)*: Exhaustive checklist of internal defensive edge cases the implementing agent must handle and cover with automated tests (see the four generic negative categories below).
5. **Assumptions & Trade-offs**:
   - *Visible (Human)* — present **Assumptions first**, then **One-Way Door Trade-offs**:
     1. **Assumptions**: Surface any prerequisite mechanism the agent had to choose because the spec stated a goal without locking the mechanism, using a 3-column table:
        `| Assumption (Defaulted To) | Alternative Considered | Impact if Wrong |`
        If every prerequisite is already locked by the spec, write: `None — all prerequisites are explicitly locked by the spec.`
     2. **One-Way Door Trade-offs**: Compact decision table (`| Decision | Chosen | Alternative | Rationale / Cost |`) containing **only** decisions passing the 4-item One-Way Door Whitelist below. Use `> [!IMPORTANT]` for irreversible or high-risk decisions when critical.
        If none exist, write: `None — all decisions in this slice are reversible and fully specified.` Never fabricate minor choices to fill the table.
   - *Collapsed (`Agent Guardrails: Reversible / Local Implementation Choices`)*: Tactical, easily reversible engineering choices outside the One-Way Door whitelist (internal helper naming, internal data structures, local library helper choices).

## Mechanical Classification Rules

Before writing, inventory every relevant design dimension using the **Design Responsibility Matrix** (so nothing important is omitted), then route each item through the **Three-Question Routing Rule** (context wins over topic) and apply the four mechanical rules (A–D) instead of guessing what is "important".

### Human–AI Routing Rule (Top-Level Triage)

Route every design item to **Visible (Human Review)** or **Collapsed (`Agent Guardrails`)** using these three questions in order:

1. **Are there multiple valid business or product answers?** (e.g., ambiguous requirements, product policy, user-facing flows/states, or who can access/mutate what) → **Visible (Human Review)**.
2. **Is it a one-way door, external contract, or irreversible/cost-bearing boundary?** (e.g., public CLI/API/schema, irreversible data migration, or external billing/email side-effects) → **Visible (Human Review)**.
3. **Is it industry-standard engineering hygiene, implementation-level security, or framework boilerplate?** (e.g., atomic temp-file writes, SQL parameterization, framework defaults like Devise setup, resource cleanup, or defensive guards) → **Collapsed (`Agent Guardrails`)**.

*Context overrides topic*: A single feature often splits across both zones. For example, adding authentication via Devise puts **access boundaries, registration policy, and custom user fields** in the visible human section, while folding **Devise initializers, bcrypt/cookie flags, and CSRF boilerplate** into `Agent Guardrails`.

### Design Responsibility Matrix (Inventory Reference)

| Dimension | Visible (Human Review) | Collapsed (`Agent Guardrails`) |
| --- | --- | --- |
| **Business Logic & Product Rules** | Core domain rules, state machines, calculations, ambiguous requirement interpretations | Internal helper decomposition, boilerplate glue |
| **Security & Trust** | Business trust boundaries: authz/ownership rules, who can access/delete data, sensitive data exposure/retention | Implementation security hygiene: SQL parameterization, XSS/CSRF/path-traversal/shell-injection guards, framework security defaults |
| **Frontend & UX** *(when applicable)* | User journeys and core UI states (normal, loading, empty, error) | CSS layout details, internal component state plumbing |
| **Data Lifecycle & Contracts** | External API/CLI/config contracts, persisted schemas, soft vs. hard delete, irreversible migrations | Internal DTOs, serialization helpers, reversible local data structures |
| **External Side-Effects & Cost** | Idempotency, retry/deduplication policy, rate/cost caps for paid APIs, billing, emails, or SMS | HTTP client timeouts, connection pooling, low-level transport retries |
| **Engineering Hygiene & Reliability** | *(Only if an explicit product/SLA decision)* | Atomic file writes (temp + rename), process-group timeouts, monotonic clocks, `ensure` cleanup, defensive nil/type checks |

*(Note: Code readability and style conventions are enforced automatically during implementation via personal coding policies and linters, not debated in Design.)*

### A. Edge Case Classifier (Product-Decision vs. Technical-Defensive)
- **Reasonable Disagreement Test**: Include an edge case in visible `Product-Decision Edge Cases` **only if** two reasonable product owners or engineers could legitimately disagree on the desired behavior (for example, ambiguous failure-continuation policy, semantic classification of borderline inputs, or non-obvious behavioral defaults).
- **No Duplication with `Usage`**: Do not repeat basic error paths in `Product-Decision Edge Cases` if they are already demonstrated in `Usage`.
- **Route to Collapsed `Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist`**: Always move the following four generic negative categories out of the human view and into `Agent Guardrails`:
  1. Missing or invalid required inputs that have only one obvious fail-fast behavior.
  2. Malformed input/serialization syntax or structural parsing errors.
  3. Obvious optional-field fallbacks (for example, treating an omitted or null optional configuration field as empty).
  4. Internal resource safety, crash/atomicity guarantees, implementation-level security hygiene, and cleanup.

### B. Trade-off Classifier (One-Way Door vs. Reversible Local Choice)
- **Whitelist** — **only** these 4 categories may appear in the visible `One-Way Door Trade-offs` table:
  1. **Persisted data formats or storage layouts** (persisted schemas or on-disk storage layouts that later slices or resume logic depend on).
  2. **External interface, invocation, or configuration contracts** (parameters, error/exit contracts, configuration schemas).
  3. **New external dependencies or runtime constraints** (third-party packages, external binaries, OS/runtime version requirements).
  4. **Cross-module architectural boundaries** (isolation models, public interfaces shared across slices).
- **Everything else → Reversible / Local Implementation Choice** (collapsed under `Agent Guardrails` in `Assumptions & Trade-offs`).
- **Mandatory Escape Hatch**: Writing `None — all decisions in this slice are reversible and fully specified.` is preferred and rewarded over padding the table with trivial trade-offs.

### C. Pre-Assumption Surfacing Rule
- **Litmus Test**: *"Did the spec/ticket state a goal where 2 or more viable prerequisite mechanisms exist, and the spec did not explicitly choose one?"*
- **Rule**: Never silently pick a prerequisite. Surface it first in `Assumptions & Trade-offs` as a row in the `| Assumption (Defaulted To) | Alternative Considered | Impact if Wrong |` table.

### D. Skeleton Ordering & Inline Data Example Rule
- Always present the **Core Domain & Collaboration Skeleton** *before* any visual diagram.
- Every public or core collaboration method in the skeleton must list `Input:` and `Output:` on separate lines with semantic meaning plus a concrete, domain-realistic example value (never abstract placeholders such as `<input>` or `<object>`).
- Keep examples concrete at data entry, transformation, and exit boundaries; avoid repeating identical nested payloads on trivial pass-through methods.


## Progressive Disclosure

- Keep the visible human sign-off surface scannable within **~1.5 screens**.
- Fold agent-only constraints, defensive test checklists, reversible local choices, and verbose schemas/payloads into inline `<details><summary>Agent Guardrails: ... (Not Required for Human Review)</summary></details>` blocks inside their respective sections. Collapsed `Agent Guardrails` blocks remain **binding parts of the Approved Design** for implementation and verification.

## Mermaid Syntax Rules

- For `flowchart` and `stateDiagram-v2` nodes, always use prefixed `snake_case` node IDs (for example, `step_call`, `state_idle`, `n1`) and wrap display labels in double quotes (for example, `step_call["Importer#call"]`) so method names, symbols (`#`, `:`, `()`), and reserved keywords (`call`, `end`, `class`, `click`, `style`, `subgraph`) render safely.
- For `sequenceDiagram`, `classDiagram`, and `erDiagram`, follow standard Mermaid syntax for participants, class names, and entity names (quoting display labels or messages only when special characters require it).

## Explicitly Prohibited

- No method body implementations or premature `private` helpers in `Sketch & Data`.
- No standalone prose `Concrete Data Trace` section separated from the skeleton.
- No redundant linear Mermaid diagrams that merely restate the `Usage` call sequence.
- No dense multi-sentence bullet lists (> 3 items) where a contract or decision table fits.
- No abstract placeholders (`<input>`, `<object>`) in skeleton `Input:` / `Output:` examples.
- No fabricated minor trade-offs to avoid writing the `None — ...` escape hatch.
