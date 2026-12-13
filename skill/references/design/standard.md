# Design Standard

Write designs in plain, natural language using the developer's working language. Keep the draft concrete, scannable, and proportional to the slice.

## Core Principles

- **Plain English, no jargon**: Avoid architecture buzzwords, filler adjectives, and abstract wrapper prose. Say what the code takes, does, returns, and rejects.
- **No cross-section repetition**: State each fact once in the section where it fits best. Do not repeat the same rule in Goal, Sketch, and Rules.
- **Scale naturally with slice complexity**: A small slice can fit on half a page. Omit any optional section that has no real substance. Never pad a simple change to look thorough.
- **Align before drafting**: If requirements have clear ambiguity or a structural fork (for example, script-style vs. object-oriented), ask one short round of clarifying questions in chat before writing the draft. If the developer already supplied a rough sketch, expand directly on it.

Personal preferences in `policies/design.md` (via `personal-policy design`) add extra formatting or terminology preferences on top of this built-in standard.

## Five-Section Structure

1. **Goal & Scope**: State what the slice does and explicitly does not do in 2–3 plain sentences. Put any **Open Decisions** that need the human's call right at the top of this section.
2. **Usage**: Show real call examples in the target language covering the happy path and the main error paths.
3. **Sketch & Data**: In the structure and data overview (Sketch & Data), prefer a Mermaid call-chain diagram plus a concise code skeleton (classes, data structures, and method signatures without method bodies) over plain-text bulleted lists. Show the core class or module method names, signatures, and the main call chain (for example, `validate_order -> execute_order -> post_order_execution`), and key input/output data shapes. Every public method and core collaboration method in the core domain model skeleton **must** carry a concise one-line responsibility comment (still without method bodies or premature `private` helpers). When a slice involves external configuration files (such as YAML or JSON) or external API input, **must** include a minimal example schema right alongside the domain model for direct comparison. **Never write method body implementations or split out private helpers prematurely.**
4. **Rules & Edge Cases**: List business rules, validation conditions, error types, immutability, ordering, and concurrency constraints that are not already obvious from Usage and Sketch.
5. **Trade-offs** *(optional)*: List only decisions that had real alternatives, using the uniform format: `Choose A over B because ...`.

## Mermaid Syntax Rules

- Always use prefixed `snake_case` for Mermaid node IDs (for example, `step_call`, `node_class`, `n1`). Never use Mermaid reserved keywords (`call`, `end`, `class`, `click`, `style`, `subgraph`) directly as node IDs.
- Always wrap node display labels in double quotes (for example, `step_call["ContactImporter#call"]`) so method names and symbols (`#`, `:`, `()`) render safely.

## Explicitly Prohibited

- No forced `Structured Behavioral Pseudocode` blocks.
- No manual tracking IDs (`CONCEPT-001`, `RESPONSIBILITY-001`, `DATA-STRUCTURE-001`, `DATA-FLOW-001`, `RATIONALE-001`, `BLOCK-001`).
- No `<!-- cw:... -->` HTML anchor comments.
