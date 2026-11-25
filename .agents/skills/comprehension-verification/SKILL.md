---
name: comprehension-verification
description: Independently verify an implemented Comprehension Workflow slice against its original Approved Design, check requirements and tests, and save evidence and findings for completion or repair.
---

# Independent Verification

Use an independent subagent or a separate fresh session. Give the verifier the slice directory, target project, candidate implementation reference and [working language](../comprehension-workflow/references/implementation-workflow.md#language) for the report prose. The verifier uses the [verification artifact contract](../../../templates/artifact-contract.md#verification) and reads the original Approved Design, its decision, requirements, Test Plan, test files, implementation and runtime context directly.

1. Check the design hash and the identity of the code and tests under review. Check the requirements for omissions and misreadings by comparing them with the original design. Inspect significant responsibility boundaries and look for observable behavior the design did not authorize.
2. For each requirement, inspect the implementation and the assertions or checks. Use the [artifact CLI](../comprehension-workflow/references/implementation-workflow.md#artifact-cli) `capture` command to run tests and other commands against the ready implementation candidate. Use the returned source-bound record and choose a fresh log path for a fresh run. A skipped, planned, or inconclusive check provides no passing evidence for that check.
3. Mark each requirement `verified`, `failed`, or `unverified` and link its evidence. Record findings with affected requirements or design locations, reproduction evidence, and a classification. If classification is uncertain after investigation, record what remains uncertain.
4. Confirm the source identity still matches the candidate after running checks. If the source changed during the pass, record the mismatch and repeat against a stable candidate before claiming passing evidence. Save and check the report with `write`. On a repeat pass, cover the current source and link prior findings to the repair record and fresh results. Keep earlier reports available.
5. Return the report to the workflow. The implementing agent handles repairs and the independent verifier performs the next pass. A Design Defect returns to Design and a new human review. An unresolved issue, exhausted repair budget, or unavailable independent context follows the Blocked path.
