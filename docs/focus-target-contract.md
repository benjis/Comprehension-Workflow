# C2.5 Focus Target contract

C2.5 defines what a developer wants explained. The contract applies to Logical Blocks and Design Rationales. A Focus level changes the depth of the explanation. Implementation, testing, contract checks, independent verification, and Design Drift detection apply at every level.

## Identity and inputs

A Focus Target is identified by the exact Design Identity and a pair of fields.

```json
{"target_type":"design_rationale","target_id":"RATIONALE-001"}
```

Use `logical_block` with a Block ID or `design_rationale` with a Rationale ID. Both IDs must be present in the corresponding collection in the A2 index. The index also supplies Rationale links. Targets are ordered by the index, Blocks first and Rationales second. An old draft without a usable index can still use the text review.

The read-only `focus-context [JSON_FILE|-]` command accepts the existing B3 assessment input. It validates the requested design and B3 evidence and requires a checked B5 Policy Snapshot. The Ruby entry point `Artifacts#focus_context(input)` returns a `FocusContext`. Use `#to_h` for its JSON-compatible representation. Both entry points leave Workflow records untouched.

## Recommendations and partial evidence

- A Block uses its existing B3 recommendation, assessments, and questions. A Block with only `needs_context` has no recommendation.
- A Rationale uses the deepest **available** recommendation from its linked Blocks, according to the frozen Policy's level order. The context lists the linked Block IDs and levels, including unavailable levels, and identifies the unresolved Block IDs. It also carries their questions with Block IDs and original line numbers. Linked Blocks are listed once, in index order.
- When some linked Blocks have a level and others do not, the Rationale still has a recommendation with `coverage: "partial"`. A consumer must present it as partial. `coverage: "complete"` means all linked Blocks have levels. Questions may still be open in either case.
- A Rationale with no linked Blocks or no usable linked recommendation has `recommendation: null`. The reason identifies which case applies.

**Before → design choice → after.** Requiring every linked Block to have a level would hide a known Walkthrough when another Block has only an open question. Take the deepest available level and retain the missing evidence. The Rationale can suggest Walkthrough with partial coverage and a link to the unresolved Block. Choosing a level for either target leaves that question open.

The read-only context includes these fields.

| Field | Meaning |
| --- | --- |
| `schema_version` | Version of the Focus context and its recommendation rules, initially `1` |
| `design` | Full A2 Design Identity, including slice, version, draft path and SHA-256 |
| `policy_sha256` | Digest of the checked B5 Policy Snapshot |
| `targets` | Typed targets with a nullable `recommendation` and the original questions in `needs_context` |
| `basis_sha256` | SHA-256 of the other context fields encoded as compact canonical UTF-8 JSON. Sort object keys recursively and preserve array order |

A recommendation carries `level` and `source`. B3 Block recommendations use `source: "b3"` and include the checked `assessments`. Derived Rationale recommendations use `source: "linked_blocks"` and include `coverage`. Rationale targets additionally include `linked_block_levels` with a `block_id` and nullable `level` for each linked Block, and `unresolved_block_ids` for those without a level. An unavailable recommendation has an `unavailable_reason`. A B3 result with a usable level can still carry open questions.

## Deterministic Focus resolution

With no selection, `FocusContext#resolve` returns the recommendations as effective levels. A selection passed to the Ruby resolver contains `design`, `policy_sha256`, `basis_sha256` and an `overrides` list. Each override contains `target_type`, `target_id` and one valid `level`. Reject malformed, unknown, mismatched or duplicate targets before resolving the list. Overrides are independent across target types.

The resolver returns `overrides` in target order, omitting entries equal to the recommendation, and `effective_focus` for all targets in the same order. Each effective result contains the typed target, its nullable `level` and `source` (`human_override`, `recommendation`, or `unselected`). Omit an override to defer to the recommendation or to return to Unselected when the target has no recommendation.

| UI level | Internal value | Logical Block delivery | Design Rationale delivery |
| --- | --- | --- | --- |
| None | `agent_managed` | No additional explanation of the implementation | No additional explanation of the design decision |
| Summary | `summary` | Concise implemented behavior and important outcomes | Concise design choice and its main justification |
| Walkthrough | `walkthrough` | Detailed implementation, actual code, control flow and key implementation decisions | Decision context, alternatives, trade-offs, constraints and consequences |
| Unselected | No effective level | Available only without a recommendation or an explicit choice | Available only without a recommendation or an explicit choice |

Rationale explanations about the design can be delivered during Design Review. Explanations about actual implementation require implementation evidence. A Logical Block walkthrough of the implementation is delivered after that evidence exists.

Focus Resolution, Clarification Resolution, and Design Approval are independent. Selecting any level leaves all questions and decision records intact. Existing clarification requirements and approval gates apply regardless of the selected level.

## Basis identity, stale selections and compatibility

The basis includes recommendations and their checked evidence. It excludes human overrides and effective choices. Project Policy edits do not alter a B5-backed context with the same design and B3 results. Changes to the assessment evidence or derived recommendations change the basis. A design revision has its own Design Identity even if its Block IDs are reused.

The resolver rejects mismatched Design Identity and Policy Snapshot before accepting overrides. A well-formed selection with matching design and Policy but a different basis raises `StaleFocusBasis` with the selected and current digests. It applies no choices and leaves the caller's selection intact. The import accepts a file so a rejected exchange remains available. Explicit reconsideration can use a new browser review based on the current Basis.

Historical B3, C1, and C2 interfaces keep their original behavior and schema. Existing Block-only review data keeps its meaning. A legacy live Policy can still be read through B3; the typed context requires a frozen snapshot and does not invent historical Rationale recommendations. Existing browser selections are not translated into the new context automatically.

## Human review session

`prepare-focus-review VERSION EXPECTED_SHA256 ASSESSMENTS_FILE|-` saves a checked Basis and renders an offline preview. Regenerate the preview with `focus-review-html VERSION EXPECTED_SHA256`. The three-argument typed preview and existing C1/C2 entries remain available.

Use `serve-review VERSION EXPECTED_SHA256 --open` to open the prepared production review and wait for a decision. The command binds to an ephemeral IPv4 loopback port. Only the randomly generated session URL serves the page and accepts same-origin JSON on POST. A validation error leaves the session available and retains the current form choices. After saving an accepted review, the command returns the saved result and exits.

Schema version `1` submissions contain `schema_version`, full `design`, and `decision`. `approve` adds `policy_sha256`, `basis_sha256`, and sparse `overrides` in index order. `clarify` adds a required `question`. `reject` adds a required `reason`. The browser submits its current in-memory choices even when localStorage is unavailable. Clarification and rejection omit Focus.

Approval validates the existing review and C3 Focus, then persists Focus and the decision under the same slice lock. A differing current Selection requires explicit `--replace EXPECTED_SELECTION_SHA256`. If Focus was written and approval publication failed, check the current Selection and retry the same choices without replacement once that Selection matches. Rejection uses the existing decision transition and verifies the snapshot from the saved review. Clarification saves the question in the existing numbered clarification history. The agent subsequently supplies the actual answer via `write`, preserving the other fields.

## C3 exchange and records

Standalone C3 exchanges contain `schema_version`, `design`, `policy_sha256`, `basis_sha256` and `overrides`. The approval path uses these same fields internally. Override entries contain `target_type`, `target_id` and `level` in index order. An empty list is valid. Unselected targets are omitted. Explicit None uses `agent_managed`.

The CLI accepts `import-focus EXCHANGE_FILE [--replace EXPECTED_SELECTION_SHA256]`. Ruby rebuilds the authoritative Focus Context from the original B3 input, checked draft and B5 snapshot. It validates the exchange and resolves the overrides. The slice lock covers checking and publishing. Preparation, rendering the prepared editable page, and imports require the current Design to be waiting for a decision.

- **Basis records** live in `versions/<version>/focus-bases/<n>.json`. Each record contains schema version, the three identities, the original validated B3 input as `assessments`, and `recorded_at`. The highest number is active. Re-preparing identical active evidence reuses its record. Preparing changed evidence appends. A previous inactive digest cannot be reactivated in the MVP.
- **Selection records** live in `versions/<version>/focus-selections/<n>.json`. Each record contains the canonical exchange fields, a path to its `basis`, `selection_sha256` and `recorded_at`. The Selection digest hashes only the canonical exchange fields as compact UTF-8 JSON, with sorted object keys and array order preserved. It excludes the path, timestamp and record number.
- **Repeated imports** under the active Basis reuse the current record when the canonical payload matches. A different selection requires the current Selection digest via `--replace`. A supplied digest must match even on a repeat. Replacement appends a record. Against a newer Basis, a newly reviewed selection starts a record for that Basis. Old Basis and Selection records remain in sequence history.

Use `focus-selection VERSION EXPECTED_SHA256` to read the active Basis reference, the latest Selection and the verified effective levels. It reports `no_selection`, `empty_overrides`, `current`, or `stale`. For `no_selection` and `stale`, effective Focus is null. With an explicitly imported empty list, the resolver returns all available recommendations and preserves Unselected targets. Read access remains available after a decision. Focus writes leave clarification records, decisions, and later engineering requirements intact.
