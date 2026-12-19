# Artifact Contract

These files record the work on one Implementation Slice. Each section specifies what to save. Replace example values with actual data. Leave an in-progress record incomplete until missing values can be recorded from a real event or source.

```text
.comprehension-workflow/implementation-slices/<slice-id>/
  slice.json
  build-design.md                  # Mandatory standalone as-built design after conformant verification
  versions/<version>/
    <version>.md                   # e.g. versions/v1/v1.md
    decision.json                  # approve or feedback decision locking <version>.md
    requirements/<n>.json
    test-plans/<n>.json
    implementation/<n>.json
    implementation/<n>/...         # Test logs captured by commit-source
    verification/<n>.json
    verification/<n>/...           # Actual command output and supporting evidence
    design-defect.json
  blocks/<n>.json
  completion.json
```

- Resolve artifact paths relative to the slice directory. Resolve paths to source, tests, and command working directories relative to the target project. Keep each reference within its base directory.
- Use ISO 8601 timestamps with a time zone. Start `<n>` at 1 and append records in numeric order. A given number identifies one actual attempt or event within its record type.
- The CLI maintains `.sequence-index.json` for published record numbers. Keep it with the slice artifacts. Restore missing originals on an integrity error so a previously used reference keeps its identity.
- Use the [artifact CLI](../references/implementation-workflow.md#artifact-cli) to save and check records. Preserve presented drafts, review records, decisions, and completed verification records. Save revisions and later verification passes as new records.
- Use the [working language](../references/implementation-workflow.md#language) for prose. Use the schema keys, enum values, IDs, and paths defined here. Keep verbatim responses and command output in their original form.

## Slice

Save `slice_id`, `title`, `goal`, `scope`, and `created_at` in `slice.json`. Use lowercase letters, digits, and hyphens in the slice ID. Name the slice directory with the same ID.

Use `create` for a new ID and `resume` to open an existing slice. Missing metadata in a directory with history is an integrity error.

## Design and review

Save the complete design in `versions/<version>/<version>.md` using the [Design Draft template](design-draft.md). Start with `v1` and increment by integer (`v1`, `v2`, `v3`, ...) on every `feedback` or `design_defect` revision.

Use this `design` object to reference a design version. Compute SHA-256 from the actual file bytes on disk.

```json
{
  "slice_id": "example-slice",
  "version": "v1",
  "path": "versions/v1/v1.md",
  "sha256": "<64 hex characters>"
}
```

| File | Fields |
| --- | --- |
| `<version>.md` | Plain Markdown following the five-section Design Standard (with inline collapsed `Agent Guardrails` `<details>` blocks). |
| `decision.json` | `design`, `decision` (`approve` or `feedback`), `human_response`, `recorded_at`, optional `supersedes` (pointing to the prior version's `decision.json` or `design-defect.json`), and `overall_feedback` (required for `feedback`). |

After `draft` saves `versions/v1/v1.md`, the slice enters `design_review / decide`. The developer may edit `vN.md` directly on disk before replying. Running `approve` re-reads `vN.md` from disk, recomputes its final SHA-256, and writes `decision.json` to lock the Approved Design. Running `feedback` records `decision.json` and moves the slice to `design / revise`, where the next `draft` creates `v(N+1).md` and `diff` outputs the exact unified diff between `vN.md` and `v(N+1).md`.

## Requirements

Save `design`, `approval` (approval record path), `recorded_at`, and a `requirements` array in `requirements/<n>.json`. Each entry contains the following fields.

```json
{
  "id": "BR-001",
  "description": "One behavior or significant architectural constraint from the design",
  "design_location": "Section name, line range, or another reference to the relevant passage"
}
```

Use unique IDs within each requirements file. When extracting requirements again, save a new file. Reference the preceding file in `supersedes` and reuse IDs for requirements whose meaning is the same. Check the requirements against the new original text when a new design version is approved.

## Test plan

Save `design`, `approval`, `requirements` (path to the requirements used), `intents_recorded_at`, `prepared_at`, and a `cases` array in `test-plans/<n>.json` **in one write** once the Acceptance Tests are ready. When revising a prepared plan, save a new file and reference the preceding plan in `supersedes`.

```json
{
  "id": "AT-001",
  "requirement_ids": ["BR-001"],
  "intent": "Conditions, action, and expected observable result",
  "tests": [{"path": "spec/example_spec.rb", "case": "Exact test case name or ID"}],
  "gap": null
}
```

For behavior an executable test cannot cover, record a `gap` with `reason` and `planned_check`. Use an empty `tests` array for an intent covered only by a gap. Every requirement needs at least one intent. Each listed test case must be locatable.

Use this plan for Acceptance Tests. If a repair or refinement discovers missing coverage of an approved requirement, save a new plan revision with its actual Acceptance Test references and a non-null `prepared_at`. Prepared plans and earlier reports remain readable by their original paths.

## Implementation

Save `design`, `approval`, `requirements`, `test_plan` (the last two are file paths), `status` (`ready_for_verification`), `recorded_at`, `changes` (array of changed paths), `summary` (TDD steps, Unit Testing Assessment, and any compatible local implementation decisions), optional `structural_decisions` (array of short strings or objects noting added or split internal classes/modules and why, in 1–2 sentences), `test_runs` (returned by `commit-source`), and `source` in `implementation/<n>.json` **in one write** after `commit-source` succeeds. Omit `structural_decisions` or pass `[]` when there is no structural delta. A repair attempt also includes `responds_to` with the preceding verification `report` path, its `finding_ids`, and `block_resolution` if resolving a block. A refinement attempt before Completion includes `refines` pointing to the conformant verification baseline.

`source` uses `git_commit` only:

- `{"kind":"git_commit","commit":"<full object ID>","scope":["lib/","spec/"]}` — the checked source, tests, and other project inputs must match the recorded commit and HEAD.

## Verification

Save the following in `verification/<n>.json`. Use a new report path and number for each independent verification pass. Store outputs in the subdirectory with the same number.

| Field | Required content |
| --- | --- |
| `design`, `approval`, `requirements`, `test_plan`, `implementation` | The design object and paths to the other files. |
| `source` | The source identity actually checked. It must match the referenced Implementation Record. If the scope changes, check it again against a matching candidate. |
| `verifier`, `recorded_at`, `environment` | A traceable identifier for the independent context or subagent, the verification time, and the runtime environment details needed to reproduce it. |
| `design_review` | Conclusions about requirements coverage, architectural responsibilities, and extra observable behavior after rereading the original design. Include verification of Acceptance and Unit Test obligations and the available test-first evidence. |
| `test_runs` | Records of commands actually executed. |
| `checks` | An array of supplementary checks. Each has `id`, `description`, `result` (`passed`, `failed`, or `inconclusive`), and either an artifact-relative `evidence` file or a `source_location` object with project-relative `path` and optional `line`. |
| `requirements_results` | Each requirement's `requirement_id`, `status` (`verified`, `failed`, or `unverified`), `evidence_ids`, and brief `summary`. |
| `findings` | Each finding's `id`, `category`, `requirement_ids` or `design_location`, `description`, and `evidence_ids`. |
| `follow_up` | For each finding checked again, save the original `report`, `finding_id`, `repair` record, current `evidence_ids`, and `status` (`resolved` or `open`). Continue to track open issues in `findings`. |
| `result` | `conformant`, `repair_needed`, `design_defect`, or `unresolved`. |

Use `implementation_drift`, `verification_gap`, `design_defect`, or `unresolved` for each finding's `category`. For insufficient evidence, use `unverified` and explain what is missing. Use `conformant` only when every requirement of the current Approved Design is verified and findings for that version have been resolved and checked again. Trace a finding that prompted a redesign through the next version's `supersedes` reference and the Design Defect record.

Use this format for commands actually run. Implementation records can use the same format and save outputs under `implementation/<n>/`. When a test tool omits counts, use `null` and explain why in `counts_note`. Capture saves `source`, `implementation`, `execution_sha256`, and `output_sha256` in the returned record and its matching `.run.json` alongside the log. The execution fingerprint covers the executable, its contents, working directory, environment, and Ruby runtime. Use distinct IDs for checks and command runs in each report. A passing test run must show at least one pass and zero failures and skips to count as positive evidence on its own. A passing file-based check requires a successful source-bound capture from the same verification attempt. Record source inspection as a `source_location` within the candidate scope.


```json
{
  "id": "RUN-001",
  "command": "Command actually executed",
  "cwd": ".",
  "exit_code": 0,
  "passed": 4,
  "failed": 0,
  "skipped": 0,
  "output": "versions/v1/verification/1/run-001.log",
  "implementation": "versions/v1/implementation/1.json",
  "source": {"kind": "git_commit", "commit": "<full object ID>", "scope": ["lib/", "spec/"]},
  "execution_sha256": "<64 hex characters>",
  "output_sha256": "<64 hex characters>"
}
```

## Design defects and blocks

- Save `design`, `approval`, `phase` where the problem was found, `design_location`, `reason`, the human-facing `impact`, `recorded_at`, and available finding or other `evidence` references in `design-defect.json`. The next design references this record so the human can review the change.
- Save `slice_id`, current `version` (`null` before a design exists), `phase`, `reason`, previous `attempts`, available `evidence` references, what is `needed` from the human, and `recorded_at` in `blocks/<n>.json`. Use `null` for `resolved_at` while the block is open. Save `resolved_at` and `resolution` before advancing again. Retain the record as evidence of the interruption.

## Completion

Save `status` (`complete`), `completed_at`, `design`, `approval`, `requirements`, `test_plan`, `implementation`, and the final `verification` path in `completion.json`.

Save Completion when the developer chooses Finish. Check that the references are readable, refer to the same Approved Design, and match the hash in the approval record. The test plan must reference the current requirements and trace each requirement to a recorded test intent. Use the current candidate's latest report, which must be `conformant`. Its implementation, requirements, and test plan references must match the completion record. Its source identity must match the Implementation Record, `build-design.md` must exist with a matching `Source Commit`, and all required evidence must be locatable. Read back and check the completion record before declaring Complete.

Complete seals the slice for phase, capture, and evidence writes. Use `resume`, `status`, or `check` to read and validate it.
