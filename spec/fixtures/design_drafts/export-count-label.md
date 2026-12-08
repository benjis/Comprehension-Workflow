# Show the export count with its label

- Slice ID `export-count-label`
- Design Version `v1.0`

## Purpose

Show the correct singular or plural label next to the row count after an export.

## New Concepts & Responsibilities

The existing export status formatter owns the wording.

## Data Structures

The formatter receives the existing nonnegative integer count and returns text.

## Design Rationale <!-- cw:design-rationale -->

## Structured Behavioral Pseudocode <!-- cw:structured-pseudocode -->

```text
Export status
  format_export_count(count: nonnegative integer) -> text
    BLOCK-001 | Choose the row label | Rationale —
    IF count is 1
      RETURN “1 row exported”.
    RETURN the count followed by “ rows exported”, including when count is 0.
```

## Critical Invariants

The displayed count is the count returned by the export.
