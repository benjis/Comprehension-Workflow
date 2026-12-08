# Artifact Contract

These files record the work on one Implementation Slice. Each section specifies what to save. Replace example values with actual data. Leave an in-progress record incomplete until missing values can be recorded from a real event or source.

```text
.comprehension-workflow/implementation-slices/<slice-id>/
  slice.json
  versions/<version>/
    draft.md
    review.json
    decision.json
    requirements/<n>.json
    test-plans/<n>.json
    implementation/<n>.json
    implementation/<n>/implementation-discoveries/<n>.json
    verification/<n>.json
    verification/<n>/...           # Actual command output and supporting evidence
    design-defect.json
  blocks/<n>.json
  completion.json
```

- Resolve artifact paths relative to the slice directory. Resolve paths to source, tests, and command working directories relative to the target project. Keep each reference within its base directory.
- Use ISO 8601 timestamps with a time zone. Start `<n>` at 1 and append records in numeric order. A given number identifies one actual attempt or event within its record type.
- The CLI maintains `.sequence-index.json` for published record numbers. Keep it with the slice artifacts. Restore missing originals on an integrity error so a previously used reference keeps its identity.
- Use the [artifact CLI](../.agents/skills/comprehension-workflow/references/implementation-workflow.md#artifact-cli) to save and check records. Preserve presented drafts, review records, decisions, and completed verification records. Save revisions and later verification passes as new records.
- Use the [working language](../.agents/skills/comprehension-workflow/references/implementation-workflow.md#language) for prose. Use the schema keys, enum values, IDs, and paths defined here. Keep verbatim responses and command output in their original form.

## Slice

Save `slice_id`, `title`, `goal`, `scope`, and `created_at` in `slice.json`. Use lowercase letters, digits, and hyphens in the slice ID. Name the slice directory with the same ID.

Use `create` for a new ID and `resume` to open an existing slice. Missing metadata in a directory with history is an integrity error.

## Design and review

Save the complete design in `draft.md` using the [Design Draft template](design-draft.md). Include the slice ID and design version. Omit the unresolved decisions section when it does not apply. Start with `v1.0`. Submitted feedback, including clarification, advances the minor number by one. Rejection and a recorded Design Defect advance the major number by one and reset the minor number to zero. A pending draft can still be revised before a decision. Retain each presented version so its exact content stays available.

Use this `design` object to reference a design version. Compute SHA-256 from the actual file bytes using a tool such as `shasum -a 256 <draft-file>`. Save the full digest as 64 lowercase hexadecimal characters.

```json
{
  "slice_id": "example-slice",
  "version": "v1.0",
  "path": "versions/v1.0/draft.md",
  "sha256": "<64 hex characters>"
}
```

| File | Fields |
| --- | --- |
| `review.json` | `design` and `prepared_at`. For a revision, also save `supersedes` with a reference to the preceding draft, review, decision, or Design Defect. |
| `decision.json` | `design`, `review` (review path), `decision` (`approve`, `feedback`, or `reject`), `human_response` (the option explicitly selected or the response verbatim), and `recorded_at`. Feedback requires `annotations` or `overall_feedback`. Rejection requires `reason` and may include `annotations`. |

When preparing a review for the first time, save the exact reference before presenting the full draft in the decision interface. For an existing review, check the saved hash against the draft. When a human responds, confirm which presentation they are answering, compute the hash again, and confirm the review is still pending for that version. Preserve recorded decisions. A valid `approve` record and its referenced draft together make up the Approved Design. Later artifacts reference both. If a check fails, stop advancing, preserve the existing files, and report the conflict.

Open the pending draft with `serve-review VERSION SHA --open` and wait for the saved decision. The browser submission includes the exact Design Identity and the decision. Each annotation contains `target_type`, `target_id`, `category`, and `comment`. The controller checks the ID and type against the saved draft and accepts these categories: `simplify`, `split`, `clarify`, `change`, `correct`, and `other`. An annotation array can contain multiple comments on one target. After feedback or rejection, `resume` returns `design / revise` and the decision path. The next review links to it through `supersedes`.

If waiting is interrupted, use `resume` for the same project and slice. Follow the saved state even if the command result was lost.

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

Save `design`, `approval`, `requirements` (path to the requirements used), `intents_recorded_at`, `prepared_at`, and a `cases` array in `test-plans/<n>.json`. Save the intents first. Keep `prepared_at` as `null` during preparation and set it after recording the intent and coverage for every requirement. When revising a prepared plan, save a new file and reference the preceding plan in `supersedes`.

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

Use this plan for Acceptance Tests. If an in-progress attempt discovers missing coverage of an approved requirement, save a new plan revision with its actual Acceptance Test references, using the same intent and preparation steps. The attempt keeps its starting plan reference while in progress and references the latest prepared plan when saved ready. Prepared plans and earlier reports remain readable by their original paths.

## Implementation

Save `design`, `approval`, `requirements`, `test_plan` (the last two are file paths), `started_at`, and `status` (`in_progress` or `ready_for_verification`) in `implementation/<n>.json`. Save the starting record for each attempt. A repair attempt also has `responds_to` with the preceding verification `report` path and its `finding_ids`. After a human resolves a block tied to that report, include the resolved block path as `responds_to.block_resolution`.

For a developer-requested behavior-preserving refinement before Completion, start a new attempt with `refines` set to the current conformant source-bound verification path. Keep that reference on ready publication and on any repair attempts for the refinement. Use the existing approved design and keep the prior attempt and report. Record new verification against the refined candidate's own Source Identity. Attempts created without refinement need no `refines` field.

At `ready_for_verification`, add `recorded_at`, `changes` (an array of source or test references), `summary` (significant implementation decisions and repairs), `test_runs` (actual results and output references in the format below), and `source`. Describe planned checks that have yet to run separately. Preserve failed results and use the actual state to decide whether to advance or repair.

Use `summary` for the Unit Testing Assessment and short references to the Acceptance and Unit TDD evidence. Record which tests were prepared first, the observed RED reason and GREEN result, and any already-GREEN baselines. Include test references for meaningful unit coverage or a justified Not Applicable assessment with existing coverage and remaining checks. Use the existing attempt output paths for interim captures. The `test_runs` array refers to actual runs of the final candidate. Include Acceptance and Unit Tests and their required project inputs in the Source Identity.

Use one of the following `source` formats to identify what was checked.

- Prefer `{"kind":"git_commit","commit":"<full object ID>","scope":["lib/","spec/"]}` when the slice can be safely committed. The checked source, tests and other project inputs must match the recorded commit. Live checks require that commit at HEAD.
- Use `file_manifest` for uncommitted material or a project without Git. Save `kind`, `scope`, `files` (each with a project-relative `path` and `sha256`), and `snapshot`. Scope individual files or directories and list all source, test, and configuration files in scope. For `snapshot`, save the project-relative `path`, `sha256`, and `restore` instructions for restoring the checked source. Reuse an existing stable snapshot or retain an archive or patch that reconstructs the checked scope. Store the snapshot outside the slice artifact directory.

### Implementation discoveries

Use `record-implementation-discovery FILE` with one compatible finding for the current attempt. The numbered `implementation/<n>/implementation-discoveries/` journal stores the exact Design and Attempt, the checked finding with its source path, digest and line, the related Block and Rationale IDs, and a timestamp. Each `IMPL-*` ID is canonical and unique within its attempt. An exact retry reuses the record. Different input with the same ID is rejected. The verifier compares saved discoveries with the Approved Design and final candidate.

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
  "output": "versions/v1.0/verification/1/run-001.log",
  "implementation": "versions/v1.0/implementation/1.json",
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

Save Completion when the developer chooses Finish. Check that the references are readable, refer to the same Approved Design, and match the hash in the approval record. The test plan must reference the current requirements and trace each requirement to a recorded test intent. Use the current candidate's latest report, which must be `conformant`. Its implementation, requirements, and test plan references must match the completion record. Its source identity must match the Implementation Record, and all required evidence must be locatable. Read back and check the completion record before declaring Complete.

Complete seals the slice for phase, capture, and evidence writes. Use `resume`, `status`, or `check` to read and validate it.
