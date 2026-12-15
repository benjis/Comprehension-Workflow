# Implementation Workflow

The workflow starts with a selected Implementation Slice. The human reviews its design first. The exact Approved Design is the implementation contract. After approval, the agent extracts requirements, prepares tests, implements the slice on a dedicated Git branch, and hands it to an independent verifier.

## Start or resume

- Use the [CW interaction guide](interaction.md) to select the project, slice, and operation.
- Store the files defined in the [Artifact Contract](../../templates/artifact-contract.md) under `.comprehension-workflow/implementation-slices/<slice-id>/` in the target project.
- For a new slice, run `prepare-source [BASE_BRANCH]` (see [Commit Gate](implementation/commit-gate.md)) before `create`. In a new session for an existing slice, run `resume` and follow the phase table below.

## Artifact CLI

Run this command with Ruby from any directory using the absolute path to your copy of the CLI:

```sh
ruby /path/to/comprehension-workflow/bin/comprehension-artifacts \
  --project /path/to/target-project --slice example-slice status
```

| Operation | When to use it |
| --- | --- |
| `version` or `--version` | Print the checkout or installed runtime version from `VERSION`. |
| `create FILE` | Save the goal and scope under a new slice ID. |
| `prepare-source [BASE_BRANCH]` | Create or switch to the dedicated slice branch (`feat/implementation/<slice-id>`) in the current checkout or worktree. |
| `resume` | Validate the history of an existing slice and return its next action. |
| `draft [FILE\|-]` | Save the exact Markdown bytes as the next integer version (`v1`, `v2`, ...) and return its SHA-256 and `absolute_path`. |
| `diff [FROM_VERSION TO_VERSION]` | Generate an exact unified diff between two saved draft versions (defaults to the latest two) plus an editor diff command. |
| `feedback [JSON_FILE\|-]` | Save human feedback for the pending Design Draft so the slice moves to `design / revise`. |
| `approve [JSON_FILE\|-]` | Re-read the current draft from disk, recompute its final SHA-256, and lock it as the Approved Design. |
| `personal-policy design`, `personal-policy implementation [LANGUAGE ...]`, or `personal-policy walkthrough` | Read [optional personal preferences](personal-comprehension-policy.md). |
| `personal-policy propose [JSON_FILE\|-]` | Prepare a read-only proposal for one developer-owned policy file. |
| `personal-policy apply APPROVED_SHA256 [JSON_FILE\|-]` | Apply an exact proposal using the complete JSON returned by `propose`. |
| `commit-source [JSON_FILE\|-]` | Run `test_commands`, capture logs, commit selected `paths`, and return `source` and `test_runs` in one step. |
| `write ARTIFACT_PATH FILE` | Save and check a JSON artifact (`requirements`, `test-plans`, `implementation`, `verification`, `design-defect`, `blocks`, `completion`). |
| `capture OUTPUT_PATH ID CWD [--source JSON_FILE] -- EXECUTABLE [ARGS]` | Run an independent verification command against the locked `git_commit` candidate. |
| `evidence ARTIFACT_PATH FILE` | Preserve a supplemental evidence file under the implementation or verification attempt. |
| `status` | Read the checked phase, next action, and relevant artifact paths. |
| `check PHASE [ACTION]` | Require the expected phase or action (nonzero exit on mismatch). |

Use `-` or omit `FILE` to read standard input. Run `status` or `check` before advancing phases.

## Language

Use the user's explicit language preference first, then applicable target project instructions, then the main language of the current conversation. Keep schema keys, enum values, IDs, and paths as defined in the Artifact Contract.

## Phases and exit conditions

| Phase | Instructions | When to advance |
| --- | --- | --- |
| Design | [Design guide](design/design.md) | The complete draft is saved and ready for Design Review. |
| Design Review | [Design Review guide](design/review.md) | The human approved the draft and the saved decision matches its hash. Feedback returns to Design for `vN+1`. |
| Requirement Extraction | [Requirements guide](implementation/requirements.md) | Requirements are saved, each with its `design_location` in the Approved Design. |
| Test Preparation | [Test Preparation guide](implementation/test-preparation.md) | Executable Acceptance Tests (or explicit gaps) are ready and `test-plans/<n>.json` is saved in one write. |
| Implementation | [Implementation guide](implementation/implementation.md) | Tests pass, `commit-source` committed the `git_commit`, and `implementation/<n>.json` is saved in one write. |
| Verification | [Verification guide](implementation/verification.md) and [Verified Implementation Review](#verified-implementation-review) | A current conformant report makes the candidate eligible for Finish or Refine. |
| Complete | [Completion record](../../templates/artifact-contract.md#completion) | The developer chose Finish and `completion.json` passes its checks. |

## Verification outcomes

| Outcome | Next action |
| --- | --- |
| Conformant | Present [Verified Implementation Review](#verified-implementation-review). |
| Implementation Drift | Fix the implementation or tests, run `commit-source`, save the next `implementation/<n>.json`, and verify again. |
| Verification Gap | Add missing checks/tests or revised requirements/test plan, then verify again. |
| Design Defect | Save `design-defect.json`, return to Design, and review `vN+1`. |
| Unresolved | Record a block in `blocks/<n>.json` and request human input. |

Allow up to two automatic repair attempts per approved design version. If issues remain after the limit, save a block with the triggering report in `evidence`.

## Verified Implementation Review

At `verification / record_completion` (when `status` reports `build_design` as `pending`, `stale`, or `current`), first apply the [Build Design guide](implementation/build-design.md) against the verified `git_commit` (creating or updating `build-design.md` only if there is a structural delta from the Approved Design). Then present the design version, `git_commit` Source Identity, verification outcome, a 1-line coverage count (`Tested: X/Y; Gaps/Not Tested: Z` — and if `Z > 0` when `build-design.md` is omitted, explicitly list each `⚠️ Not Tested` gap and its reason in chat), changed files, any remaining limitations, and a brief Build Design summary with a link to `build-design.md` (or `Build Design: No structural delta from Approved Design`). Link the actual source or diff. Offer:

- **Walkthrough / Explain** using the [Walkthrough guide](walkthrough/walkthrough.md), then return to Verified Review.
- **Refine** using the [Refine guide](implementation/refine.md) for a behavior-preserving improvement.
- **Finish** by saving `completion.json` and confirming `check complete done`.

## Resume after an interruption

1. Run `resume` and check `slice.json` (or `completion.json` if complete).
2. Resolve any open [block](../../templates/artifact-contract.md#design-defects-and-blocks) first.
3. Follow the phase table for the reported `phase / action` (`design / revise`, `design_review / decide`, `requirement_extraction / extract`, `test_preparation / prepare`, `implementation / implement`, `implementation / repair`, or `verification / verify`).
