# Artifact Contract

These files record the work on one Implementation Slice. Each section specifies what to save. Replace example values with actual data. Leave an in-progress record incomplete until missing values can be recorded from a real event or source.

```text
.comprehension-workflow/implementation-slices/<slice-id>/
  slice.json
  versions/<version>/
    draft.md
    policy-snapshot.json            # For reviews prepared with Policy snapshots
    review.json
    decision.json
    clarifications/<n>.json
    focus-bases/<n>.json
    focus-selections/<n>.json
    requirements/<n>.json
    test-plans/<n>.json
    implementation/<n>.json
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
| `policy-snapshot.json` | `schema_version` (integer `1`), `design`, `policy_sha256`, and the complete effective B2 `policy`. The digest covers compact UTF-8 JSON with object keys sorted recursively and array order preserved. |
| `review.json` | `design` and `prepared_at`. For a new review add `policy_snapshot` with the version-relative-to-slice `path` and `sha256` of its effective Policy. For a revision, also save `supersedes` with a reference to the preceding draft, review, decision, or Design Defect. |
| `clarifications/<n>.json` | Historical records contain `design`, `question`, and `recorded_at`. Add the actual `answer` to a pending request once. Leave the Design decision pending. |
| `decision.json` | `design`, `review` (review path), `decision` (`approve`, `feedback`, or `reject`), `human_response` (the option explicitly selected or the response verbatim), and `recorded_at`. Feedback requires `annotations` or `overall_feedback`. Rejection requires `reason` and may include `annotations`. For a snapshot-backed review, the input and saved decision require the presented `policy_sha256`. |

When preparing a review for the first time, save the exact reference before presenting the full draft in the decision interface. For an existing review, check the saved hash against the draft. When a human responds, confirm which presentation they are answering, compute the hash again, and confirm the review is still pending for that version. Preserve recorded decisions. A valid `approve` record and its referenced draft together make up the Approved Design. Later artifacts reference both. If a check fails, stop advancing, preserve the existing files, and report the conflict.

Preparing a new review saves the snapshot under the slice lock before publishing the review. If preparation stops after the snapshot is saved, retry the review using that original snapshot. Restore the original snapshot or reference on a linked integrity error. Reviews that predate snapshots keep their original shape. A Policy query for such a review reports `legacy_live`, with the current project Policy and a null digest.

## Focus exchange

Open the prepared typed review with `serve-review VERSION SHA --open` and wait for the committed result. The browser submission includes the exact Design Identity and decision. Only approval carries Focus and persists it before the existing approval transition. Feedback and rejection store the revision request in `decision.json`. Each annotation contains `target_type`, `target_id`, `category`, and `comment`. The annotation array can contain multiple independent comments for the same target and category. The controller checks the ID and type against the exact saved draft in the decision and validates the category (`simplify`, `split`, `clarify`, `change`, `correct`, or `other`). `resume` returns `design / revise` with the path in `feedback` or `rejection`; the next review links back through `supersedes`.

If waiting is interrupted, use `resume` for the same project and slice. The saved artifacts govern the next action even if the command result was lost. While `status` and `resume` report `design_review / decide`, they include `unanswered_clarifications` when historical questions remain. The field lists checked artifact paths in recording order. Answer those records before reopening the pending review.

Use `prepare-focus-review` and `import-focus` to publish numbered Focus records while the current design is pending a decision. Keep these records in the sequence index. The latest Basis is active. Each Basis stores the exact design, frozen Policy digest, B3 assessment input, and reconstructed basis digest. A Selection references its Basis and contains canonical typed overrides and the digest of the canonical exchange. Replacement appends a Selection after a locked comparison with the expected current Selection digest. Both record types have a schema version and a recording timestamp. Use `focus-selection` to query active and historical state. Focus writes do not record Design decisions or resolve clarifications.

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

- Prefer `{"kind":"git_commit","commit":"<full object ID>","scope":["lib/","spec/"]}` when the slice can be safely committed. The checked source, tests and other project inputs must match the recorded commit. Live checks require that commit at HEAD. Completion source excerpts read the recorded commit directly.
- Use `file_manifest` for uncommitted material or a project without Git. Save `kind`, `scope`, `files` (each with a project-relative `path` and `sha256`), and `snapshot`. Scope individual files or directories and list all source, test, and configuration files in scope. For `snapshot`, save the project-relative `path`, `sha256`, and `restore` instructions for restoring the checked source. Reuse an existing stable snapshot or retain an archive or patch that reconstructs the checked scope. Store the snapshot outside the slice artifact directory.

### Attempt-bound explanations

Use `record-implementation-discovery FILE` with the escalation input for one current-attempt finding. A compatible, Policy-escalated Summary or Walkthrough is saved in the numbered, immutable `implementation/<n>/implementation-discoveries/` journal. Registration requires frozen Policy and resolved Design Focus. Each record stores the exact Design and Attempt, Policy digest, canonical input digest, the checked finding with initial source evidence and resolved depth, related Block IDs and associated Rationale IDs, and a timestamp. `IMPL-*` IDs are canonical and unique within an attempt. An exact retry reuses the record. A different escalated submission with the same ID is rejected. A later attempt has its own journal.

Use `target_type: implementation_discovery` to capture a registered discovery. A Walkthrough includes teaching notes and a concrete example. Progress includes registered discoveries without captures. Ready publication finalizes any registered discoveries even if there are no captures. The code-aligned artifact binds the ordered journal paths and records through `discovery_sha256` using the Policy Snapshot canonical JSON representation. Source and explanation digests still bind the final candidate and verification. A discovery explanation marked passed requires the exact code-aligned digest, a verifier note and linked verification evidence.

At the start of an attempt, read `focus-selection VERSION SHA` for the Approved Design. A current selection or explicit empty overrides provides the resolved levels. Keep no selection, stale basis and unselected targets distinct. All approved behavior still requires implementation and verification.

Use `evidence` to save one Markdown file under the attempt directory. Optionally add `comprehension` to the ready Implementation Record.

```json
{
  "implementation": "versions/v1.0/implementation/1.json",
  "source_sha256": "<canonical digest of the source object>",
  "selection": {"path": "versions/v1.0/focus-selections/1.json", "sha256": "<selection_sha256>"},
  "artifact": {"path": "versions/v1.0/implementation/1/explanation.md", "sha256": "<Markdown bytes SHA-256>"},
  "targets": [{
    "target_type": "logical_block",
    "target_id": "BLOCK-002",
    "level": "walkthrough",
    "section": "unicode-normalization",
    "source_ranges": [{"path": "lib/slugifier.rb", "start_line": 9, "end_line": 10, "sha256": "<candidate file SHA-256>"}],
    "test_run_ids": ["RUN-001"]
  }]
}
```

The Design Identity and full Source Identity come from the enclosing attempt. Calculate `source_sha256` using the compact canonical JSON form used by Policy and Focus digests. Section names match unique Markdown headings outside code fences and use lowercase letters, digits and hyphens. Several targets may reference a shared section. Map Summary and Walkthrough targets separately. None does not need a section.

Resolve Git ranges against the candidate commit. For file manifests, use bytes that match the manifest and restore its snapshot if the workspace changed. Ranges carry the file digest and line bounds. Optional `test_run_ids` refer to the same attempt.

### Code-aligned explanations

During an `in_progress` Attempt, use `capture-comprehension ATTEMPT FILE` to record a completed Focus Target. The input is one Code-Aligned target entry with `target_type`, `target_id`, `level`, `source_ranges`, `overview`, `notes`, and an `example` when required. Use the overview and line notes to retain significant implementation decisions. The typed target ID resolves the Approved Design context or the attempt-local discovery record. Supply each source range with the full-file SHA-256 of the bytes you reviewed. Omit evidence until runs exist if needed. Finalization uses the final Attempt's recorded test runs for entries with no evidence references.

The CLI appends numbered revisions under `versions/<version>/implementation/<n>/comprehension-captures/`. Each revision binds the exact Attempt, Approved Design and Focus Selection. Use `comprehension-progress ATTEMPT` or `resume` to read the latest entry for each requested Target, with `current`, `missing` or `needs_reconciliation`. A changed or missing mapped file requires reconciliation, even when the original line range still exists. Read the changed code, update the ranges and explanation as needed, and save a new revision with current digests. Multiple targets can share the same source and each target can reference multiple ranges.

Writing a ready candidate with capture revisions automatically finalizes the captured content. Use `finalize-comprehension ATTEMPT CANDIDATE_FILE` to request the same coverage check even if no captures exist. Finalization checks the excerpts against the candidate Source Identity and attaches a Code-Aligned JSON artifact and a compatible Markdown projection. The ready record's `comprehension.capture` lists capture revision paths and any explicit gaps. The JSON's optional `gaps` array holds the typed target identity, `status` (`missing` or `stale`), and `reason` for each excluded entry. A gap remains separate from the functional result. For finalized captures, Completion Review displays explanations only after matching independent checks, and otherwise shows the gap.

A new attempt can attach `comprehension.code_aligned`, a `{ "path": "...", "sha256": "..." }` reference to JSON evidence under that attempt. Keep the Markdown artifact and its existing target mapping for compatibility. The JSON uses `schema_version: 1` and binds the same `design`, `implementation`, canonical `source_sha256`, and `selection_sha256`. The selection digest is null only if there is no Selection. Use one entry per requested typed Target with `target_type`, `target_id`, `level`, `source_ranges`, `overview`, `notes`, and `evidence`. Omit None and Unselected Targets.

- `source_ranges` use the existing path, full-file digest, and inclusive line bounds. The renderer reads the bytes from the verified Git commit, a retained tar/tar.gz snapshot, or a directly retained copy with the same full-file digest. It checks that digest and escapes the verbatim excerpt. Unsupported archives and missing or stale ranges produce an explicit delivery gap.
- `notes` contain `path`, `line`, and explanatory `text`. They render separately from source. A Logical Block Summary needs concise notes and an `overview`. A Logical Block Walkthrough also needs an `example` with ordered `steps` and a `kind` of `illustrative` or `executed`. An executed example needs an `evidence` reference to a successful final verification run whose output contains those steps.
- For a rationale, use `overview` to explain the decision and any trade-offs supported by the design history. The renderer shows the corresponding Approved Design text and verified code. Examples and line notes can be included when they help explain a boundary.
- `evidence` references use `{ "record": "versions/.../verification/1.json", "id": "VFY-001" }`. Reference the final Attempt, its verification report or an earlier version's verification report for historical findings. A referenced ID must exist in that record.
- Independent verification uses the existing per-target review and adds `comprehension_review.code_aligned_sha256` for the bytes it checked. Legacy explanation checks retain their meaning. A separately generated artifact can be available for human review before an independent check confirms delivery.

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

Completed legacy slices can be read as historical records. If an open slice has older command evidence without source binding, capture fresh evidence for its current candidate before completing it. Preserve earlier files and their references.

The verifier may add `comprehension_review` with the checked `artifact_sha256` and a `targets` array. For each reviewed explanation, record `target_type`, `target_id`, `level`, `result` (`passed`, `failed`, or `inconclusive`), a `note`, and optional `evidence_ids` from that report. A passing explanation check means the prose, source and evidence were checked at the requested depth. It can describe a candidate that failed functional verification. Report explanation gaps separately from functional findings.

### Per-target verification coverage

In new Independent Verification Reports, add `target_coverage` with integer `schema_version: 1` and a `targets` array. Use the exact `target_type` and `target_id` for each requested Summary or Walkthrough and registered Implementation Discovery. Each row also has `status` and a nonblank verifier `note`. Report coverage independently of whether an explanation exists. A missing row means `uncovered`. A report with no coverage section displays **Coverage not recorded**.

| Status | Additional fields and evidence |
| --- | --- |
| `directly_tested` | `evidence_id` must name a source-bound test run in this report. `test_case` contains the project-relative `path` in candidate scope and the exact case `name`. The note identifies the assertion and explains which target behavior it verifies. |
| `verified_another_way` | `evidence_id` must name a passing check in this report. Point to an exact line in the candidate source or a successful source-bound captured probe from this report. The note explains what the check establishes about the target. |
| `uncovered` | The note explains what proof is missing. Omit evidence fields. |

For a directly tested case, use the normal verification `capture` command to save the runner's per-case results. A runner or its formatter emits a line of the form `CW_TEST_CASE {"path":"spec/retry_spec.rb","name":"returns the first result on retry","result":"passed"}` only after that exact case has passed. Use a project-relative path and the full case name. The controller checks the named passing result in the saved output, its digest and its candidate and report binding. The independent verifier checks the semantic connection to the target. Simply reaching a method or recording an aggregate suite pass is insufficient.

For RSpec, pass a command like this after the verification capture's `--` separator. It preserves the runner outcome and emits records only for examples the runner marked passed.

```sh
ruby -rjson -ropen3 -e '
  output, status = Open3.capture2("bundle", "exec", "rspec", "--format", "json", *ARGV)
  puts output
  if status.success?
    JSON.parse(output).fetch("examples").each do |example|
      next unless example.fetch("status") == "passed"
      path = example.fetch("file_path").delete_prefix("./")
      name = example.fetch("full_description")
      puts "CW_TEST_CASE #{JSON.generate(path: path, name: name, result: "passed")}"
    end
  end
  exit(status.exitstatus || 1)
' spec/retry_spec.rb
```

Report coverage references are local to that report. Contextual evidence in code-aligned explanations, including inherited candidate test runs, does not establish target coverage. Invalid coverage claims must be corrected before saving the report. Use `uncovered` when evidence is unavailable. This classification does not change the functional outcome or explanation-delivery status.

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

Save Completion when the developer chooses Finish. Check that the references are readable, refer to the same Approved Design, and match the hash in the approval record. The test plan must reference the current requirements and trace each requirement to a recorded test intent. Use the current candidate's latest report, which must be `conformant`. Its implementation, requirements, and test plan references must match the completion record. Its source identity must match the Implementation Record, and all required evidence must be locatable. Read back and check the completion record before declaring Complete. Walkthrough and comprehension feedback are optional.

Complete seals the slice for phase, capture, and evidence writes. Use `resume`, `status`, or `check` to read and validate it.

`comprehension-delivery VERSION SHA` reports functional conformance and comprehension delivery independently. A completed slice uses the exact historical Implementation and Verification references in Completion. For the current open design, functional conformance is pending when a conformant report's source no longer matches the workspace. The historical report remains available by its original path. During repair or refinement the query uses the newest attempt and only a report about that attempt. Delivery statuses are `not_required`, `delivered`, `partial`, `missing`, `stale`, and `no_valid_focus`, with target results and explanation links when available.

### Human comprehension feedback

`completion-html VERSION SHA` renders a checked standalone reading page. `serve-completion-review VERSION SHA --open` opens the same content in a one-shot submission session. Add `--explanation FILE` to preview a separate checked artifact, such as a new presentation of a historical attempt. The exact bytes identify it alongside the final Attempt. `completion-feedback VERSION SHA` reads the latest matching response or reports `not_acknowledged`. Supply the same `--explanation FILE` when querying a separate artifact.

Feedback appends `comprehension-acknowledgements/<n>.json` after Completion. Each record contains `schema_version`, `recorded_at`, `response`, and a `review` identity with `design`, `implementation`, `source_sha256` and `explanation_sha256`. A response is `understood` (sign off), `explanation_needed` (clarification required), or `potential_issue` (not ready to sign off). The latter two require free text. An exact repeat is idempotent while the same response is current. Asking an identical question again after it has been answered starts another clarification. Acknowledgement is self-reported and independent of approval, functional verification and Completion.

`resume` preserves technical `complete / done` and adds `human_review` with its own status and next action. A valid saved walkthrough may contain explicit explanation gaps. Older slices without a usable saved walkthrough report `unavailable` for the automatic browser review, and retain their technical Completion. Use `completion-answer ACKNOWLEDGEMENT_PATH [JSON_FILE|-]` with an `answer` string for the latest clarification on the saved walkthrough. It writes `comprehension-answers/<n>.json` with the exact `review` identity, `feedback` path, `answer`, `recorded_at`, and `schema_version: 1`. The answer is immutable and can be retried with the same text. Once it is saved, resume offers the same browser review again.

Completion HTML uses Rouge during generation for offline syntax colours. `bundle install` sets it up in the development checkout. For a standalone CLI installation, install `rouge` in the Ruby environment used to run the CLI. If Rouge or a language lexer is unavailable, the renderer displays the same verified code as plain text.

After a session ends, answer a recorded question using the final implementation evidence. Investigate a recorded concern using the existing verification and defect procedures before treating it as a confirmed issue. Preserve the completed records in either case.
