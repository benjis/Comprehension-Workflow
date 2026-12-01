# Structured Behavioral Pseudocode Specification

## Default presentation

Use **Behavior-Oriented Natural Language**. State what the system does in the reader's working language, using the same domain terms as the rest of the design. Use separate, indented steps for decisions, meaningful ordering, and nested paths. Language-independent keywords such as `IF`, `ELSE`, `FOR EACH`, `RETURN`, and `SKIP` are optional. Choose wording, capitalization, and punctuation for readability.

## What the contract covers

- Name the responsible components, meaningful public interfaces, inputs, and outputs.
- Show the main path and meaningful branches. Make state changes, side effects, required ordering, and failure outcomes clear enough to derive acceptance scenarios.
- Include approved architectural decisions and invariants. Where a mechanism is essential to a guarantee, name it and explain the result it must preserve. If the design commits to atomic file replacement, say that readers see either the complete old file or the complete new file. If a request is idempotent, state what a retry returns and which side effect occurs only once. Name the component responsible for persistence when that ownership is part of the design.
- Leave private helpers, local variables, language idioms, and incidental implementation mechanics to the coding agent. Implementations can organize their source differently while preserving the required behavior and approved architecture.

Follow the [Design Standard's Logical Block rules](design-standard.md#39-logical-blocks) for actual drafts. Those rules cover headings, method fences, indentation, Block markers, and Rationale references. When a draft includes explanatory examples in its pseudocode section, put them under a subheading after the official method fences.

## Examples

In all three versions, a selection request may create a record or encounter an existing one.

### Good

```text
SelectionManager
  select(requested_id) -> SelectionRecord or SelectionConflict
    BLOCK-001 | Resolve the requested selection | Rationale —
    Read the current selection.
    IF it has the requested ID
      RETURN the existing record.
    IF a selection exists with a different ID
      RETURN a selection conflict. Keep the existing record intact.
    Create and save the requested selection.
    RETURN the new record.
```

Each path gives a result and identifies whether the stored selection changes. A reviewer can derive tests for retry, conflict, and first creation.

### Less preferred — too code-like

```python
existing = store.current()
if existing is not None:
    if existing.id == requested_id:
        return existing
    return SelectionConflict()
created = SelectionRecord(requested_id)
store.save(created)
return created
```

The same three outcomes are present. Assignments, member access, constructors, and storage calls make the reviewer interpret implementation choices that the selection contract leaves open.

### Less preferred — too vague

> Validate the request and handle errors.

A reviewer still needs to know which condition causes a conflict, whether a retry returns the existing record, and when the system creates or changes stored state.
