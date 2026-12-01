# Import contacts

## New Concepts & Responsibilities

### CONCEPT-001 · Contact Validator

Checks name and email before a contact can be stored.

### CONCEPT-002 · Email Address

Identifies a contact during deduplication.

### RESPONSIBILITY-001 · Validate before writing

Reject invalid contacts and report their row numbers.

## Data Structures

### DATA-STRUCTURE-001 · Contact row

A row contains a name and an email.

### DATA-FLOW-001 · Import stream

Rows enter the importer and valid contacts are written to the contact store.

## Design Rationale

### RATIONALE-001 · Write the accepted contacts together

Commit the accepted contacts together so readers see a complete import.

## Structured Behavioral Pseudocode

```text
Importer
  import(rows) -> ImportReport
    BLOCK-001 | Classify input rows | Rationale RATIONALE-001
    FOR each row
      Reserve the email for duplicate detection.
      Reject the row if its name or email is invalid.
    Commit the accepted contacts together.
    RETURN the import report.
```
