# Implementation Workflow

The workflow starts with a selected Implementation Slice. The human reviews its design and behavior first. The exact Approved Design is the implementation contract. The agent extracts requirements from it, prepares tests, implements the slice, and hands it to an independent verifier.

## Start or resume

- Give your coding agent access to this workflow repository and the target project. Load the `comprehension-workflow` Skill using your agent's skill discovery, or ask the agent to read its [entry file](../SKILL.md) directly. Supply the target project and the slice's goal and scope. Write code, tests, and workflow artifacts in the target project.
- Store the files defined in the [Artifact Contract](../../../../templates/artifact-contract.md) under `.comprehension-workflow/implementation-slices/<slice-id>/` in the target project. The contract defines the base for each relative path so later sessions can locate the same design, source, and evidence.
- For a new slice, use `create` with the chosen ID and metadata before drafting. In a new session for an existing slice, use `resume` with the same target project and slice ID. Follow the [resume procedure](#resume-after-an-interruption) and load instructions for each phase as you enter it.

The agent needs access to the project files, the ability to run the Ruby CLI, and a way to ask the human for decisions. Design Review supports native choices or a numbered text prompt. Independent Verification can use a subagent or a separate fresh session.

## Artifact CLI

Run this command with Ruby from any directory. Use the absolute path to this repository's executable when working in another project.

```sh
ruby /path/to/comprehension-workflow/bin/comprehension-artifacts \
  --project /path/to/target-project --slice example-slice status
```

Keep that prefix and replace `status` with the operation you need. All artifact paths in the command arguments are relative to the slice directory.

| Operation | When to use it |
| --- | --- |
| `create FILE` | Save the goal and scope under a new slice ID. An existing ID produces an error. |
| `resume` | Validate the history of an existing slice and return its next action. |
| `draft VERSION FILE` | Save the exact Markdown bytes. The result includes the computed SHA-256. |
| `review VERSION` | Create or read the checked review. Present the exact saved draft and retain the returned SHA-256 for the decision. |
| `decision VERSION PRESENTED_SHA approve\|reject FILE` | Save an explicit human decision for the presented review. Supply a JSON object with `human_response` and, for rejection, `reason`. |
| `write ARTIFACT_PATH FILE` | Save and check a JSON artifact in the [contract layout](../../../../templates/artifact-contract.md). Use the same path to finalize an unfinished plan, attempt, or block. |
| `capture OUTPUT_PATH ID CWD [--source JSON_FILE] -- EXECUTABLE [ARGS]` | Run a noninteractive command in a project-relative working directory. Supply the current source identity for an in-progress implementation attempt. Verification uses the ready candidate's recorded source. |
| `evidence ARTIFACT_PATH FILE` | Preserve a supplemental evidence file under the implementation or verification attempt. |
| `status` | Read the checked phase, next action, and relevant artifact paths. |
| `check PHASE [ACTION]` | Require the expected phase or action. A mismatch, invalid artifact, or broken reference produces a nonzero exit. |

Use `-` or omit `FILE` to read standard input. `write slice.json FILE` remains an alias for `create FILE`. If a create response was interrupted, use `resume` to check whether the slice exists.

A saved command result includes the child process's `exit_code`. The CLI exit code indicates whether saving the evidence succeeded. The capture command checks the source before and after execution. A retry reuses an existing capture only when its source, implementation reference, command, working directory, and execution fingerprint match. Choose a new log path for a fresh run. Include the returned record in `test_runs` only for the same candidate. Keep interim runs against earlier source as diagnostics.

Use the CLI to save records and run `status` or `check` before advancing. Phase names in the output use lowercase snake case. For example, after the human approves a pending draft, require `check requirement_extraction extract`. After a conformant report, the workflow remains at `verification record_completion` until `completion.json` is saved and `check complete done` succeeds.

The CLI checks file integrity, artifact shapes, references, and recorded outcomes. The agent still confirms what the human actually approved and the independent verifier still assesses whether the evidence exercises each requirement.

## Language

Use the user's explicit language preference first, then applicable target project instructions, then the main language of the current conversation. Write user-facing messages, design sections, and artifact prose in that working language. Use natural, direct language and retain familiar technical terms. Localize template headings when useful and preserve their required order.

Keep schema keys, enum values, IDs, and paths as defined in the Artifact Contract. Preserve the exact saved text of a draft under review or an Approved Design when presenting or referencing it. Record the user's actual response and tool output as received.

## Phases and exit conditions

| Phase | Instructions | When to advance |
| --- | --- | --- |
| Design | [Design Skill](../../comprehension-design/SKILL.md) | The complete draft is saved and ready for Design Review to present. |
| Design Review | [Design Review Skill](../../comprehension-design-review/SKILL.md) | The human explicitly approved the presented design, and the saved decision matches the draft hash. Clarification leaves the same design pending. A recorded rejection with a reason returns to Design. |
| Requirement Extraction | [Requirement Extraction Skill](../../comprehension-requirements/SKILL.md) | The requirements are saved, each with its source location in the Approved Design. |
| Test Preparation | [Test Preparation Skill](../../comprehension-test-preparation/SKILL.md) | Test intents and actual test references or explicit gaps are saved. The referenced tests are ready. |
| Implementation | [Implementation instructions](#implementation) | Code, tests, and the implementation record are saved. A source revision or snapshot is ready for independent verification. |
| Verification | [Verification Skill](../../comprehension-verification/SKILL.md) | The independent report and execution evidence are saved. Each requirement has enough evidence and all findings are resolved before the completion record is written. |
| Complete | [Completion record](../../../../templates/artifact-contract.md#completion) | The completion record and its references pass the checks. Complete is terminal. |

Before advancing, read back the phase's files and check the required content and references against the current design. Resume an unfinished step when its output has yet to be saved. An integrity error means persisted history is missing or inconsistent. Preserve the remaining files and restore the original missing or inconsistent record before resuming. Advance automatically until Design Review needs a human decision, a block prevents progress, or the workflow is complete.

## Implementation

1. Read the Approved Design, requirements, test plan, Acceptance Tests, and target project's coding conventions. Confirm that the approval still matches the saved design, then implement from the saved test intents.
2. Work within the approved responsibilities and behavior. Choose local code organization and private helpers as needed. If progress requires changing a significant design decision or observable behavior, save a Design Defect and return to Design for a new approval.
3. Save the in-progress attempt before capturing tests. Prepare the source identity for the workspace you are about to test and pass it with `capture --source JSON_FILE` as shown above. Save the [Implementation Record](../../../../templates/artifact-contract.md#implementation) with `write`. Include source and test references, significant choices, and the captures bound to that final source. If initial implementation or repair was interrupted, resume the existing attempt and inspect the actual changes.
4. Hand the candidate to the independent verifier when ready. For a repair, record the changes and the corresponding findings so the verifier can check them again.

## Verification outcomes

| Outcome | Next action |
| --- | --- |
| Conformant | Confirm that the report covers the current candidate, then check the evidence and references and save the completion record. |
| Implementation Drift | Fix the implementation or tests that diverge from the Approved Design, then verify independently again. |
| Verification Gap | Add checks, evidence, or tests. If the extracted requirements omitted or misread the original design, save revised requirements and a revised test plan. Verify the current candidate independently again. |
| Design Defect | Save the conflicting design provisions, evidence, and impact. Return to Design and put the new version through Design Review. |
| Unresolved | Record what was attempted, what remains uncertain, and what decision is needed from the human. Enter Blocked. |

If a report has several kinds of findings, address Design Defect or any Unresolved issue that prevents progress first. Other repairable findings can share an attempt. Allow up to two automatic repair attempts per approved design version. Save each attempt with its finding references before repairing. After an interruption, resume that attempt and account for attempts already used. If issues remain after the limit, save the block and include the triggering report in `evidence`. After the human resolves that block, the next attempt references the resolved block in `responds_to.block_resolution`.

## Resume after an interruption

1. Read `slice.json` to confirm the goal and scope. If `completion.json` exists, check that its references lead to the design as approved, the source actually verified, and the evidence.
2. Find the latest design version by numeric order. Read the draft, review, decision, and any saved reason for a change. Address any open [block](../../../../templates/artifact-contract.md#design-defects-and-blocks) first. A rejection or recorded Design Defect leads to a new draft based on the saved reason. A pending decision leads to Design Review.
3. If the current design has been approved and its hash matches, find the first unmet exit condition. Before initial implementation, use the latest requirements for the current design and the latest test plan based on those requirements. Resume any unfinished preparation. Once an implementation attempt exists, resume it if it is in progress. If the latest attempt is ready, look for the latest independent report that references it and matches its source identity. Verify if no report matches. Follow the outcome of a matching report.
4. Each implementation and verification record references the exact requirements and test plan it used. Save revisions as new records so earlier reports retain their original references. If the source or tests in scope change, save a new candidate and source identity before verifying again.
