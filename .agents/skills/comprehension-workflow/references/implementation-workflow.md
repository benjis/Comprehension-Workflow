# Implementation Workflow

The workflow starts with a selected Implementation Slice. The human reviews its design and behavior first. The exact Approved Design is the implementation contract. The agent extracts requirements from it, prepares tests, implements the slice, and hands it to an independent verifier.

## Start or resume

- Give your coding agent access to the target project. Load the `comprehension-workflow` Skill using your agent's skill discovery, or ask the agent to read its [entry file](../SKILL.md) directly. Supply the target project and the slice's goal and scope. Write code, tests, and workflow artifacts in the target project.
- Store the files defined in the [Artifact Contract](../../../../templates/artifact-contract.md) under `.comprehension-workflow/implementation-slices/<slice-id>/` in the target project. The contract defines the base for each relative path so later sessions can locate the same design, source, and evidence.
- For a new slice, choose its [source workspace](#source-workspace), then use `create` with the chosen ID and metadata before drafting. In a new session for an existing slice, use `resume` with the same checkout and slice ID. Follow the [resume procedure](#resume-after-an-interruption) and load instructions for each phase as you enter it.

The agent needs access to the project files and a runner for the Ruby CLI. The browser is the primary Design Review surface. The Design Review Skill documents the waiting and recovery procedure and the historical text-only path. Independent Verification can use a subagent or a separate fresh session.

### Source workspace

For a new slice, resolve the target Git repository root and inspect its status and registered worktrees. Choose an unused sibling or other dedicated path and run `prepare-source WORKTREE [BASE_BRANCH]` before creating any slice records. It opens `feat/implementation/<slice-id>` in a separate worktree or reuses the current checkout if it is already on that branch. For a new branch it uses the selected integration branch or the configured remote default. If the intended base is unclear, ask the developer for the branch. The command leaves the starting checkout and its edits in place.

Use the returned `project` for both code and every Artifact CLI command. Retain this location and the slice ID for handoff. If the slice branch is already checked out elsewhere, the command returns its location. Confirm that it contains the intended slice and that no other agent is using it before resuming there. An unattached existing branch can be opened at its existing tip. If this slice's records already exist, resume where they are saved. Keep historical records and uncommitted work in place and use the snapshot path if safe Git isolation is unavailable. Use `create` only for a new slice ID.

## Artifact CLI

Run this command with Ruby from any directory. Use the absolute path to the Artifact CLI for your copy of the Workflow.

```sh
ruby /path/to/comprehension-workflow/bin/comprehension-artifacts \
  --project /path/to/target-project --slice example-slice status
```

Keep that prefix and replace `status` with the operation you need. All artifact paths in the command arguments are relative to the slice directory.

| Operation | When to use it |
| --- | --- |
| `version` or `--version` | Print the checkout or installed runtime version directly from its `VERSION` file. No project or slice arguments are needed. |
| `create FILE` | Save the goal and scope under a new slice ID. An existing ID produces an error. |
| `prepare-source WORKTREE [BASE_BRANCH]` | Open the dedicated slice branch without switching the starting checkout, or report why a snapshot may be needed. |
| `resume` | Validate the history of an existing slice and return its next action. |
| `draft VERSION FILE` | Save the exact Markdown bytes. The result includes the computed SHA-256. |
| `review VERSION` | Create or read the checked review. Present the exact saved draft and retain the returned SHA-256 for the decision. |
| `design-index VERSION EXPECTED_SHA256` | Validate and print the Block, Rationale, and annotation target locations in a saved draft as JSON. Use its version and SHA-256 from `draft` or `review`. This query also works on completed slices. |
| `review-html VERSION EXPECTED_SHA256 [ASSESSMENTS_FILE\|-]` | Render the offline C1/C2 preview on standard output. Supply B3 assessments to preview Block Focus. For a live typed Design Review use `serve-review`. |
| `focus-review-html VERSION EXPECTED_SHA256 [ASSESSMENTS_FILE\|-]` | Render the typed offline review from its prepared Basis. Supply assessments only to preview a version without a prepared Basis. |
| `prepare-focus-review VERSION EXPECTED_SHA256 ASSESSMENTS_FILE\|-` | Save the checked Basis and render a pending offline review with Submit Review. |
| `serve-review VERSION SHA --open` | Serve the prepared review in the default browser and wait for a committed decision. The command returns the saved artifact. |
| `import-focus EXCHANGE_FILE [--replace EXPECTED_SELECTION_SHA256]` | Validate a standalone C3 exchange against the active Basis without recording a design decision. |
| `focus-selection VERSION EXPECTED_SHA256` | Read the active Basis and latest selection, including effective Focus when the selection matches. |
| `comprehension-delivery VERSION EXPECTED_SHA256` | Read functional conformance and the independent explanation result for the latest candidate or completed attempt. |
| `capture-comprehension ATTEMPT FILE` | Save one requested Target’s verified ranges and authored explanation during an in-progress Attempt. |
| `comprehension-progress ATTEMPT` | Read saved Targets and identify missing captures or mapped files that changed. |
| `finalize-comprehension ATTEMPT CANDIDATE_FILE` | Publish a ready candidate with code-aligned content and explicit gaps, including when no captures exist. |
| `completion-html VERSION SHA` | Render the completed implementation and its code-aligned explanations as a standalone reading page. |
| `serve-completion-review VERSION SHA --open` | Open the interactive Human Completion Review and wait for the recorded response. |
| `completion-feedback VERSION SHA` | Read the last response for this exact review, or report `not_acknowledged`. |
| `completion-answer ACKNOWLEDGEMENT_PATH [JSON_FILE\|-]` | Save the answer to the latest clarification for the completed walkthrough. Supply a JSON object with an `answer` string. |
| `policy-for-design VERSION EXPECTED_SHA256` | Read the effective Policy and its provenance for a saved review, including completed slices. |
| `design-recommendations [JSON_FILE\|-]` | Validate assessments against the saved design and effective project Policy, then print levels, evidence, and questions as JSON. |
| `focus-context [JSON_FILE\|-]` | Read B3 assessments for a design reviewed with a frozen Policy and print its typed Focus Targets and checked recommendation basis. This query does not save selections. |
| `implementation-escalations [JSON_FILE\|-]` | Check implementation findings for the current in-progress attempt and print their levels and suggested next action. |
| `record-implementation-discovery [JSON_FILE\|-]` | Check and register one compatible Summary or Walkthrough discovery for the current attempt. |
| `decision VERSION PRESENTED_SHA approve\|feedback\|reject FILE` | Save an explicit human decision for the presented review. Supply a JSON object with `human_response`, `reason` for rejection, annotations or `overall_feedback` for feedback, and the presented `policy_sha256` for a snapshot-backed review. |
| `write ARTIFACT_PATH FILE` | Save and check a JSON artifact in the [contract layout](../../../../templates/artifact-contract.md). Use the same path to finalize an unfinished plan, attempt, or block. |
| `commit-source FILE` | Test and commit the exact selected paths in an in-progress attempt, then return the checked Git identity or a snapshot fallback reason. |
| `capture OUTPUT_PATH ID CWD [--source JSON_FILE] -- EXECUTABLE [ARGS]` | Run a noninteractive command in a project-relative working directory. Supply the current source identity for an in-progress implementation attempt. Verification uses the ready candidate's recorded source. |
| `evidence ARTIFACT_PATH FILE` | Preserve a supplemental evidence file under the implementation or verification attempt. |
| `status` | Read the checked phase, next action, and relevant artifact paths. |
| `check PHASE [ACTION]` | Require the expected phase or action. A mismatch, invalid artifact, or broken reference produces a nonzero exit. |

Use `-` or omit `FILE` to read standard input. `write slice.json FILE` remains an alias for `create FILE`. If a create response was interrupted, use `resume` to check whether the slice exists.

A saved command result includes the child process's `exit_code`. The CLI exit code indicates whether saving the evidence succeeded. The capture command checks the source before and after execution. A retry reuses an existing capture only when its source, implementation reference, command, working directory, and execution fingerprint match. Choose a new log path for a fresh run. Include the returned record in `test_runs` only for the same candidate. Keep interim runs against earlier source as diagnostics.

Use the CLI to save records and run `status` or `check` before advancing. Phase names in the output use lowercase snake case. For example, after the human approves a pending draft, require `check requirement_extraction extract`. After a conformant report, the workflow remains at `verification record_completion` until `completion.json` is saved and `check complete done` succeeds.

The CLI checks file integrity, artifact shapes, references, and recorded outcomes. The agent still confirms what the human actually approved and the independent verifier still assesses whether the evidence exercises each requirement.

## Project Policy

Use `ComprehensionWorkflow::Policy.load_for_project(project_root)` to read the bundled policy and examples for an existing project directory. To customize them, add `.comprehension-workflow/comprehension-policy.yml` at that root.

```yaml
version: 1
examples:
  rails_model_validation:
    level: walkthrough
    reason: This email check determines whether an account can be migrated.
  rails_account_transfer:
    language: Ruby
    framework: Rails
    behavior: A transfer is rejected when the destination account is suspended.
    reason: The rule changes the outcome of the transfer.
    category: business_logic
```

The `categories` and `examples` mappings are optional. Supply only the fields that change for an existing ID. A new category needs `description` and `level`. A new example needs `language`, `behavior`, `reason`, and `category`. The optional `framework` adds context. An example uses its explicit `level` if present, or inherits the level of its category after project overrides.

The example above gives account-migration validation a walkthrough. The example's behavior and reason describe when it applies, even when other checks use the same Rails API. An absent project file uses the shipped defaults. Invalid project files raise `PolicyError`.

## Logical Block recommendations

Prepare the review with `review VERSION`. Run `design-index VERSION EXPECTED_SHA256` to obtain its identity and block line ranges. Read the draft, its linked rationale, and the rules returned by `policy-for-design VERSION EXPECTED_SHA256` for that review. The `policy_source` is `snapshot` for a frozen Policy and `legacy_live` for reviews prepared before snapshots. The latter describes current project settings. For a snapshot, keep the returned `policy_sha256` with the material presented to the human and submit the same digest in the decision JSON.

Build a JSON object with `design` copied from the index and `blocks` keyed by every indexed Block ID. Use evidence from the Block to explain its behavior and impact. Linked rationale and existing code can add context. Use an example ID only when its behavior and reason apply to the Block. Two uses of the same Rails API can call for different levels.

Each Block needs at least one of `assessments` or `needs_context`. An assessment includes `category`, `line`, `reason`, and optional `example_ids`. A context question includes `line` and `reason`. Each provided list must be nonempty, and each cited line must be inside the Block. For example, one entry in `blocks` might be:

```json
{
  "BLOCK-002": {
    "assessments": [
      {
        "category": "schema_constraints",
        "example_ids": ["rails_model_validation"],
        "line": 26,
        "reason": "An invalid email prevents account migration."
      }
    ],
    "needs_context": [
      {"line": 27, "reason": "Who can approve a manual exception?"},
      {"line": 28, "reason": "Who receives the resolution notification?"}
    ]
  }
}
```

Run `design-recommendations FILE` using the same project and slice, or pass the JSON on stdin with `design-recommendations -`. The result is a read-only query. Display it separately from the exact draft being approved. For each Block, give its level and cite its evidence lines and reasons. If questions remain, say the level is based on the behavior that is clear so far and list every question with its line, even for `walkthrough`. For a Block with only questions, show that the recommendation is pending. Handle material unanswered questions through the existing Clarification process. If the draft has no indexable Blocks or the query fails, explain why recommendations are unavailable and use the existing text review.

## Language

Use the user's explicit language preference first, then applicable target project instructions, then the main language of the current conversation. Write user-facing messages, design sections, and artifact prose in that working language. Use natural, direct language and retain familiar technical terms. Localize template headings when useful and preserve their required order.

Keep schema keys, enum values, IDs, and paths as defined in the Artifact Contract. Preserve the exact saved text of a draft under review or an Approved Design when presenting or referencing it. Record the user's actual response and tool output as received.

## Phases and exit conditions

| Phase | Instructions | When to advance |
| --- | --- | --- |
| Design | [Design Skill](../../comprehension-design/SKILL.md) | The complete draft is saved and ready for Design Review to present. |
| Design Review | [Design Review Skill](../../comprehension-design-review/SKILL.md) | The human explicitly approved the presented design, and the saved decision matches the draft hash. Submitted feedback, including clarification, returns to Design for a minor revision. Rejection with a reason returns to Design for a major revision. |
| Requirement Extraction | [Requirement Extraction Skill](../../comprehension-requirements/SKILL.md) | The requirements are saved, each with its source location in the Approved Design. |
| Test Preparation | [Test Preparation Skill](../../comprehension-test-preparation/SKILL.md) | Test intents and actual test references or explicit gaps are saved. The referenced tests are ready. |
| Implementation | [Implementation instructions](#implementation) | Code, tests, and the implementation record are saved. A source revision or snapshot is ready for independent verification. |
| Verification | [Verification Skill](../../comprehension-verification/SKILL.md) | The independent report and execution evidence are saved. Each requirement has enough evidence and all findings are resolved before the completion record is written. |
| Complete | [Completion record](../../../../templates/artifact-contract.md#completion) and [Interactive Completion Review](#interactive-completion-review) | The completion record and its references pass the checks. Technical Completion is terminal. Human review is tracked separately. |

Before advancing, read back the phase's files and check the required content and references against the current design. Resume an unfinished step when its output has yet to be saved. An integrity error means persisted history is missing or inconsistent. Preserve the remaining files and restore the original missing or inconsistent record before resuming. At Design Review, wait for the human using the Design Review Skill's instructions and continue from the recorded decision.

## Implementation

1. Read the Approved Design, requirements, test plan, Acceptance Tests, and target project's coding conventions. Confirm that the approval still matches the saved design.
2. Work within the approved responsibilities and behavior. Choose local code organization and private helpers as needed. If progress requires changing a significant design decision or observable behavior, save a Design Defect and return to Design for a new approval.
3. Save the in-progress attempt before changing behavior or capturing tests. Follow [test-driven development](#test-driven-development) for suitable executable behavior in initial and repair attempts. Assess meaningful decisions as they arise and register eligible discoveries through [Implementation escalation](#implementation-escalation). If implementation or repair was interrupted, resume and inspect the actual changes and capture progress.
4. Run the full relevant test suite, including the prepared executable Acceptance Tests, against the final candidate. Once the required tests pass, run the [Commit Gate](#commit-gate). Use the resulting Source Identity with `capture --source JSON_FILE` to save the required test results against that exact candidate.
5. Reconcile discoveries and captures before marking the attempt ready. Include source, tests, significant choices, and [test execution evidence](#test-execution-evidence) in the [Implementation Record](../../../../templates/artifact-contract.md#implementation), then hand the candidate to the independent verifier. For a repair, include the changes and the findings they address.

### Test-driven development

Acceptance Tests prepared in Test Preparation check whether the candidate satisfies the Approved Design. Test-driven development guides how you build or repair that candidate, one behavior at a time. Use the target project's test tools and conventions.

1. **Select a behavior.** Pick a small, meaningful increment based on the Approved Design and its saved Behavioral Requirements. Choose a stable public boundary (a Test Seam) where a caller or user can observe the result. Reuse a prepared Acceptance Test when it can show the increment clearly, such as detecting a duplicate email. Otherwise, add a focused test where it helps, such as a component test for a validation rule. Avoid duplicating coverage or mapping tests one-to-one to Logical Blocks. Assert observable behavior and keep private helpers and incidental structure out of the test. Preserve the approved expectations.
2. **RED.** Before implementing the behavior, run the selected Acceptance Test or write and run the focused test. Read the output and confirm the test ran and failed because the specific expected behavior was missing or incorrect. Fix syntax errors, missing test dependencies, and setup problems before counting a failure as RED. If the test already passes, record existing coverage if the behavior is already present. If the test misses the behavior, refine the test and rerun it before proceeding.
3. **GREEN.** Implement the smallest production change that satisfies the test. Rerun the same test and observe it pass. Keep unrelated changes out of the increment.
4. **REFACTOR.** With the test passing, improve the implementation where it helps and preserve observable behavior. Rerun the affected tests and observe them pass after any refactor. Continue directly if no cleanup is needed.
5. **Repeat.** Move to the next behavior and repeat the cycle until the approved requirements are implemented. Run the full relevant suite, including prepared executable Acceptance Tests, against the final candidate before recording the result. Report any checks that could not run.

Choose the test or check that fits the behavior. Configuration may need a validator or integration test. UI and infrastructure behavior may need an integration test. Characterization tests can establish a baseline in legacy code, and a regression test can demonstrate a defect before its fix. For an increment where a meaningful test-first cycle is impractical, such as a prose-only change or an unavailable test environment, explain the specific limitation and perform the strongest available check. Report what was checked and what remains unverified. An exception applies only to the affected increment. Claim a test-first cycle only when you observed the intended failure before changing the behavior and observed the test pass afterward.

### Commit Gate

Review the working and staged changes, then list the exact slice-owned files and the full scope required to check the candidate. Include the source, tests, setup and configuration used to verify it. Prefer a scope of `["."]` in a clean dedicated checkout so changes anywhere in the project invalidate live evidence. Use a narrower scope only when it covers every project input used by the checks and outside changes cannot affect the results. If the scope is unclear, ask the developer to identify it.

Run `commit-source FILE` while the attempt is in progress. Supply a JSON object such as:

```json
{
  "paths": ["lib/importer.rb", "spec/importer_spec.rb"],
  "scope": ["."],
  "message": "Implement contact importer",
  "test_commands": [["bundle", "exec", "rspec", "spec/importer_spec.rb"]]
}
```

Use project-root-relative file paths, including deletions. Supply the required test commands as argument arrays run from the project root. An empty list is allowed when the Test Plan contains no executable tests. The gate checks for unrelated staged changes and partially staged files, runs the tests, stages only the selected paths, and compares the commit with the checked candidate. It returns `{"source": {...}}` with the full Git commit ID and its scope. An existing matching commit is reused. Extract the inner `source` object for `capture --source` and save it unchanged in the ready attempt. Keep interim test results as diagnostics and use the passing captures from this identity in `test_runs`.

A `file_manifest` fallback is supported for non-Git projects, legacy checkouts, conflicting staged work, ignored source, and other unsuitable Git states. Build and retain the [manifest and snapshot](../../../../templates/artifact-contract.md#implementation) for the same scope and use them for candidate captures and verification. If a test fails, fix the candidate before proceeding. If Git rejects the commit, preserve the selected staged files and report the cause. The developer can resolve the Git configuration, hook, or permission issue, or continue with a snapshot of the checked candidate. If a hook or concurrent edit produces an unexpected commit, stop and inspect the result with the developer before recording any identity. Leave unrelated changes, Git configuration and hooks in place. Local commit authorization is limited to the current slice.

### Test execution evidence

- As you go, retain representative RED and GREEN outputs with the existing `capture` command. Supply the source identity of the workspace being tested with `capture --source JSON_FILE` and use a fresh log path for each fresh run. Inspect the captured output and the child process's `exit_code`. Keep interim captures as attempt-local diagnostics.
- In the Implementation Record's existing `summary`, name the behaviors developed test-first and link representative output paths with the observed failure reason and subsequent pass. Include any justified exceptions and the outcome of alternative checks. Report missing execution evidence explicitly, including when resuming. Tests that exist or pass now cannot establish that an earlier RED run happened.
- Use `test_runs` for actual runs against the final candidate, including the full relevant suite and any failed results from that candidate. Earlier captures may refer to a different source, so cite them in the summary. Independent Verification performs its own checks of the candidate against the Approved Design.

### Comprehension delivery

Before coding, read the Approved Design's `focus-selection` result. Implementation, requirements, tests, and verification retain their full scope at every Focus level. As each requested Block or Rationale is implemented, use `capture-comprehension` to save the source ranges and authored explanation. Use `resume` or `comprehension-progress` to find missing and stale captures. Read any changed source before resubmitting its mapping and explanation.

Before writing Ready for Verification, run the [Policy reconciliation](#implementation-escalation). Then use `finalize-comprehension` with the ready candidate to freeze the [code-aligned content](../../../../templates/artifact-contract.md#code-aligned-explanations) and identify remaining gaps. The renderer retrieves the actual source from the verified commit or retained snapshot. Have the independent verifier check the exact JSON digest alongside the Markdown mapping. After verification, use `comprehension-delivery` to check the final result and link the final attempt's explanations at Completion.

### Interactive Completion Review

After saving and checking technical Completion, run `resume` and use its `human_review` fields. Automatically open the live browser walkthrough with `serve-completion-review VERSION SHA --open` when the next action is `present`. Take the exact version and SHA from `human_review.review.design`. Give the human the browser submission instructions and the loopback URL if the opener fails. Use `completion-html` for an optional offline reading copy.

Keep the one-shot command running and wait using the runner's supported mechanism. If the runner yields a session handle, wait on that same session within the runner's actual limits. After a submission or interruption, check `resume` before continuing. Reuse a live pending browser session where possible. Reopen the same checked walkthrough if the session stopped before a submission was saved.

| Saved human-review state | What to do |
| --- | --- |
| `pending` | Present the browser review. If an answer is already saved, share it with the human when needed and reopen the review. |
| `signed_off` | Report the saved sign-off and finish. |
| `clarification_required` | Read the saved question at `human_review.latest`. Answer using final verified implementation evidence, save the actual answer with `completion-answer` using the acknowledgement path, share the explanation, and reopen the same review. |
| `pending_with_feedback` | Preserve and address the human's concern. Keep sign-off pending and reopen when the human wants to reconsider. Use the existing verification and defect procedures for any separately confirmed issue. |
| `unavailable` | Explain why a checked walkthrough cannot be presented. Preserve technical Completion and any existing records. A usable historical sidecar may be reviewed explicitly with `--explanation`. |

If the turn must end before the human review is resolved, check `resume` first. Tell the human whether their response was saved. If the page is live, they can submit there and then say **“Resume Comprehension Workflow”** in the Agent conversation if it does not continue automatically. If the page stopped, the same instruction can reopen the pending review. If a response is already saved, use it on resume without asking for another submission. Functional Conformance, Comprehension Delivery, and Human Comprehension sign-off remain separate.

### Implementation escalation

Use the following JSON format when assessing implementation findings against the Approved Design.

- `design` is the exact approved identity and `implementation` is the current in-progress attempt path.
- `candidates` is a list of findings, which can be empty. Give each finding a distinct ID such as `IMPL-001`, a `relation`, the observed `fact`, and a `comparison` with the approved behavior.
- Reference the project-relative filename, current file SHA-256, and line number in `source`. Include the approved draft's `design_line` and any relevant `block_ids`.
- For `new_compatible` findings, include `assessments` with a Policy `category`, a `reason`, and optional applicable `example_ids`. Use `policy-for-design VERSION EXPECTED_SHA256` for the approved version to obtain its rules.

Choose each relation after comparing the actual effect with the approved contract.

| Relation | How to use it |
| --- | --- |
| `already_designed` | The refund amount check already appears in the Approved Design. Keep its original focus. |
| `new_compatible` | A row lock makes concurrent retries behave as the Approved Design requires. A new technical mechanism can get its own `IMPL` explanation when it implements approved behavior or leaves the contract intact. |
| `design_conflict` | A new 90-day cutoff rejects a refund that satisfied the approved balance limit. Treat new material rules, authorization conditions, and state changes that lack approval as Design Defects, even if other approved rules still hold. |
| `needs_context` | The effect of exhausting retries is unclear, or the design's authorization cannot be established. State what is missing and investigate before deciding whether the change fits the contract. |

Assess a discovery when the actual code shows a meaningful new decision, such as a concurrency invariant, significant data transformation, or a new dependency boundary. Compare it against the Approved Design before deciding its explanation level. Skip routine checks, behavior the Design already covers, and duplicate descriptions of the same fact. Use the read-only `implementation-escalations` command to review a batch, or `record-implementation-discovery` with the same envelope containing one candidate to evaluate and register it in one operation. For snapshot-backed, resolved Design Focus, register each compatible Summary or Walkthrough and use its stable, attempt-local `IMPL-*` ID with `capture-comprehension` and `target_type: implementation_discovery`. A Policy level of None creates no target.

When the action is `design_defect_required`, save `versions/<version>/design-defect.json` through the existing [Design Defect procedure](../../../../templates/artifact-contract.md#design-defects-and-blocks) and return to Design Review. When it is `needs_context`, gather evidence and reassess. Use the existing block record if the missing context prevents progress.

**Policy reconciliation before Ready.** Read `comprehension-progress ATTEMPT` and compare registered discoveries against the current diff, tests, and significant decisions made during the attempt. Evaluate overlooked decisions, register any remaining eligible findings, and revisit compatibility when the affected code changed. Update stale captures from current source and leave explicit gaps where an explanation cannot be delivered. Apply this checkpoint on resumed and repair attempts too. The Agent judges significance and compatibility. The controller includes every registered target in finalization, even if no capture exists. For legacy attempts without resolved Focus, keep compatible escalations in the Implementation Record summary.

An empty list and `action: continue` apply to the submitted findings only. Independent Verification still reviews the candidate source, tests, and evidence against the Approved Design and checks for important omissions and Design Drift.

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

**Resume Comprehension Workflow** continues an existing project and slice. Run `resume` with that identity before relaunching or repeating any step. The saved records remain authoritative if a review process or its stdout is lost.

1. Read `slice.json` to confirm the goal and scope. If `completion.json` exists, check that its references lead to the design as approved, the source actually verified, and the evidence. Use the saved `human_review` action to continue [Interactive Completion Review](#interactive-completion-review).
2. Use the latest checked design reported by the controller. Address any open [block](../../../../templates/artifact-contract.md#design-defects-and-blocks) first. Use the `feedback` decision path for a minor revision and the `rejection` or `design_defect` path for a major revision. At `design_review / decide`, answer any historical records referenced by `unanswered_clarifications` first. Otherwise, continue an available review session or reopen the exact pending draft with its valid Focus Basis.
3. If the current design has been approved and its hash matches, find the first unmet exit condition. Before initial implementation, use the latest requirements for the current design and the latest test plan based on those requirements. Resume any unfinished preparation. Once an implementation attempt exists, resume it if it is in progress. If the latest attempt is ready, look for the latest independent report that references it and matches its source identity. Verify if no report matches. Follow the outcome of a matching report.
4. Each implementation and verification record references the exact requirements and test plan it used. Save revisions as new records so earlier reports retain their original references. If the source or tests in scope change, save a new candidate and source identity before verifying again.
