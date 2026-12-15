# Design preferences

- For an important data shape, include a compact field-contract table (`Field | Type | Meaning | Example`) alongside the minimal schema when a single example value clarifies the contract.
- When `Rules & Edge Cases` has more than 6 rows, add a leading `Category` column so validation, error handling, and boundary rules scan cleanly by group.
- For small state machines (3–4 states), prefer a compact state transition table over a `stateDiagram-v2` diagram.
- Fold example payloads longer than 15 lines into a `<details>` block so the main draft stays easy to scan.
