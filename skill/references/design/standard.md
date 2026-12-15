# Design Standard

Write designs in plain, natural language using the developer's working language. Optimize for high-signal, scannable Markdown structures mapped to a human engineer's mental model rather than dense prose or bullet lists. Keep the draft concrete, scannable, and proportional to the slice.

## Core Principles

- **Plain English, no jargon**: Avoid architecture buzzwords, filler adjectives, and abstract wrapper prose. Say what the code takes, does, returns, and rejects.
- **No cross-section repetition**: State each fact once in the section where it fits best. Do not repeat the same rule in Goal, Sketch, and Rules.
- **Scale naturally with slice complexity**: A small slice can fit on half a page. Omit optional sections only when they genuinely have no substance. Never pad a simple change to look thorough.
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
| Simple single-component / linear API | Schema + Interface Skeleton only | Redundant linear `flowchart` |
| Rules, boundaries & edge cases | Compact Markdown `Table` (`Scenario / Condition \| Expected Behavior`) | Dense bullet lists (> 3 items) |
| Key trade-offs & implicit decisions | Decision `Table` + `> [!IMPORTANT]` callout (when critical) | Burying decisions inside method comments or prose |
| Long payloads / secondary details | `<details><summary>...</summary></details>` collapsible block | Flattening secondary details into the main flow |

## Five-Section Structure

1. **Goal & Scope**: State what the slice does and explicitly does not do (Non-Goals / Scope boundaries) in 2–3 plain sentences. Put any **Open Decisions** that need the human's call right at the top of this section.
2. **Usage**: Show real, annotated call examples in the target language covering the happy path and the main error paths. Use a `diff` block when illustrating a Before / After change to an existing API or behavior.
3. **Sketch & Data**: Present the structural overview using the right primitives from the mapping table above:
   - **Conditional, purpose-fit Mermaid diagram**: Do **not** include a Mermaid diagram by default. Include one **only** when it adds structural clarity that code and text cannot easily convey — specifically for 2+ collaborating components (`sequenceDiagram`), non-linear state transitions or retry lifecycles (`stateDiagram-v2`), 3+ domain-object relationships (`classDiagram` / `erDiagram`), or multi-stage branching data transformations (`flowchart`). **Never** generate a linear diagram that merely restates the call sequence already shown in `Usage`.
   - **Minimal external schema** *(when applicable)*: When a slice reads external configuration files (such as YAML or JSON) or external API input, **must** include a minimal example schema right alongside the domain model for direct comparison.
   - **Responsibility-only code skeleton**: Show core classes, data structures, and method signatures without method bodies. Every public method and core collaboration method in the core domain model skeleton **must** carry a concise one-line responsibility comment (still without method bodies or premature `private` helpers). **Never write method body implementations or split out private helpers prematurely.**
4. **Rules & Edge Cases**: Present business rules, validation conditions, error types, immutability, ordering, and concurrency constraints (not already obvious from `Usage` and `Sketch & Data`) as a **compact Markdown contract table**: `| Scenario / Condition | Expected Behavior |` (optionally adding a `Category` column only when there are many rules). Keep each row atomic and concise so a reviewer can scan all constraints in seconds and each row maps cleanly 1:1 to acceptance test cases in Implementation.
5. **Trade-offs** *(omit only if truly none)*: Present non-obvious choices as a **scannable Markdown decision table**: `| Decision | Chosen | Alternative | Rationale / Cost |`. Explicitly surface **implicit, high-impact behavioral decisions** — such as lazy vs. eager side effects, explicit vs. implicit state persistence, fail-fast vs. tolerant fallback, or ownership/mutability boundaries — instead of burying them inside method comments or prose. Use a `> [!IMPORTANT]` callout for irreversible or high-risk invariants when appropriate. **Only omit this section when the slice genuinely has no non-obvious trade-offs or implicit behavioral decisions.**

## Progressive Disclosure

- Keep the primary design draft scannable within **~1.5 screens** so a reviewer can grasp the full contract quickly.
- Move verbose example payloads, secondary error details, or extended rationale into collapsible `<details><summary>...</summary></details>` blocks so reviewers can expand them on demand without cluttering the main flow.

## Mermaid Syntax Rules

- For `flowchart` and `stateDiagram-v2` nodes, always use prefixed `snake_case` node IDs (for example, `step_call`, `state_idle`, `n1`) and wrap display labels in double quotes (for example, `step_call["Importer#call"]`) so method names, symbols (`#`, `:`, `()`), and reserved keywords (`call`, `end`, `class`, `click`, `style`, `subgraph`) render safely.
- For `sequenceDiagram`, `classDiagram`, and `erDiagram`, follow standard Mermaid syntax for participants, class names, and entity names (quoting display labels or messages only when special characters require it).

## Explicitly Prohibited

- No forced `Structured Behavioral Pseudocode` blocks.
- No manual tracking IDs (`CONCEPT-001`, `RESPONSIBILITY-001`, `DATA-STRUCTURE-001`, `DATA-FLOW-001`, `RATIONALE-001`, `BLOCK-001`).
- No `<!-- cw:... -->` HTML anchor comments.
- No redundant linear Mermaid diagrams that merely restate the `Usage` call sequence.
- No dense multi-sentence bullet lists (> 3 items) where a contract or decision table fits.
