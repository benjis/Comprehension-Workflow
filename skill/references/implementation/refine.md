# Refine Verified Code

Use this procedure at `verification / record_completion` (or `refresh_candidate` when the workspace drifted from a conformant candidate) if the developer requests a behavior-preserving improvement before Finish.

1. Compare the requested change with the Approved Design. If it changes observable behavior, interfaces, invariants, or consequential decisions, record a [Design Defect](../../../templates/artifact-contract.md#design-defects-and-blocks) instead of refining.
2. Keep the current slice branch and worktree, and follow [Implementation](implementation.md) (including TDD, clear Acceptance/Unit Test separation, mandatory public-interface Unit Tests for any newly created or split behavioral class/module, Unit Testing Assessment, and `personal-policy implementation [LANGUAGE ...]`).
3. Run `commit-source` (see [Commit Gate](commit-gate.md)) to test, capture, and commit the refined changes.
4. Save the next `versions/<v>/implementation/<n>.json` **in one write** with `refines` set to the baseline conformant verification path, `status: "ready_for_verification"`, `source`, and `test_runs`.
5. Run [Independent Verification](verification.md) on the new `git_commit`. After a conformant report, update or remove `build-design.md` per the [Build Design guide](build-design.md), return to [Verified Implementation Review](../implementation-workflow.md#verified-implementation-review), and optionally [propose a Personal Policy update](../personal-comprehension-policy.md#grow-a-personal-policy).
