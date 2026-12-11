# Implementation

Read the Approved Design, requirements, Test Plan, prepared Acceptance Tests, and the target project's engineering requirements. Run `personal-policy implementation [LANGUAGE ...]` using the [Personal Comprehension Policy guide](../personal-comprehension-policy.md) and apply any compatible preferences.

## Implementation comprehensibility

Implement the Approved Design and preserve the approved contracts. Keep behavior traceable to its requirements, Acceptance Tests, test results, and independently checked source.

1. Use names that describe the value, responsibility, or unit.
2. Give significant business outcomes distinct, clear meanings within the approved interface.
3. Simplify control flow and data structures so major decisions and state changes are easy to follow.
4. Add a short comment only when the business reason for a constraint, invariant, or ordering dependency would otherwise be hard to infer.
5. Record compatible local implementation decisions directly in the Implementation Record `summary`. If progress requires changing a significant design decision or observable behavior, record a [Design Defect](../../../templates/artifact-contract.md#design-defects-and-blocks) and return to Design.

## Test-driven development

Follow TDD for both test levels: **Acceptance Tests** cover observable behavior from the Approved Design, and **Unit Tests** cover independently testable component behavior and edge cases.

1. **RED.** Before changing production behavior for a small increment, run the relevant prepared Acceptance Tests and write/run a small batch of Unit Tests. Confirm a relevant assertion fails because the expected behavior is missing or wrong (a setup or syntax failure is not RED).
2. **GREEN.** Implement the smallest change that satisfies the tests and preserves approved contracts, then rerun the Unit Tests and selected Acceptance Tests.
3. **REFACTOR.** Clean up the code while keeping behavior unchanged and rerun affected tests.

Intermediate RED/GREEN runs during development do **not** require `capture --source`. Summarize the TDD steps, compatible local decisions, and the **Unit Testing Assessment** (or justified Not Applicable note) in the Implementation Record `summary`.

## Delivery

Once all required tests pass, run [Commit Gate](commit-gate.md) (`commit-source`) to run the test commands, capture logs, commit the slice-owned paths, and obtain `source` and `test_runs`. Then save `versions/<v>/implementation/<n>.json` **in one write** with `status: "ready_for_verification"`, `source`, `test_runs`, `changes`, and `summary` (and optional `structural_decisions` if you added or split internal classes or modules compared with the Approved Design, noting what changed and why in 1–2 sentences), and hand off to [Independent Verification](verification.md). Do **not** write `build-design.md` early during Implementation or TDD; it is generated only after Independent Verification returns `conformant`.
