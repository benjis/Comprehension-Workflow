# Typed review fixture

## Purpose

Check recommendation and Focus data in an offline review.

## Design Rationale

### RATIONALE-001 · Keep the sources visible

Show which facts support the recommendation.

### RATIONALE-002 · Apply the rule inside the lock

The lock keeps validation and write in one consistent scope.

### RATIONALE-003 · Validate the current reference

The recommendation can come from several related blocks.

## Structured Behavioral Pseudocode

```text
Review
  locate(path: String) -> Design
    BLOCK-001 | Check design reference | Rationale RATIONALE-003
    Return the selected design path.
```

```text
Review
  process(source: Object) -> Result
    BLOCK-002 | Check evidence reference | Rationale RATIONALE-003
    with source lock
      Validate the evidence.
      BLOCK-003 | Apply the recommendation | Rationale RATIONALE-001, RATIONALE-002
      if the evidence matches the design
        Save the decision.
    BLOCK-004 | Return the outcome | Rationale RATIONALE-002
    Return the outcome.
```
