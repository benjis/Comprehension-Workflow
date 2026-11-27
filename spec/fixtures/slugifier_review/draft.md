# Slugifier Browser Review Fixture

- Slice ID `slugifier-focus-dogfood`
- Design Version `v1.0`

## Purpose

Use a synthetic Ruby slugifier design to exercise independent Block and Rationale selections. The example input `Café 42` becomes `cafe-42`.

## Responsibilities

`Slugifier.call` accepts a String and returns a new ASCII slug. Reject other inputs with `ArgumentError` and return an empty String if there is no slug content.

## Data Structures

Normalization and slug formatting use separate Strings so callers keep their original input.

## Design Rationale

### RATIONALE-001 · Preserve Latin letters with decomposable accents

Decompose accents before applying the ASCII filter. This lets the filter retain the base letter in `Café` after the combining mark is removed.

## Structured Behavioral Pseudocode

```text
Slugifier
  call(input: Object) -> String
    BLOCK-001 | Validate the input type | Rationale —
    if input is not a String
      raise ArgumentError

    BLOCK-002 | Normalize Unicode and remove marks | Rationale RATIONALE-001
    Decompose input with Unicode NFD, then remove combining marks
    Lowercase the remaining text

    BLOCK-003 | Join ASCII runs with hyphens | Rationale —
    Replace runs outside ASCII a–z and 0–9 with a single hyphen
    Remove any leading or trailing hyphen and return the result
```

## Critical Invariants

- The source String remains unchanged.
- Output has only lowercase ASCII letters, digits, and single internal hyphens.
- A decomposable Latin accent preserves the base letter before the ASCII filter.
