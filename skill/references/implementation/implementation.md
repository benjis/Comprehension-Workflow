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

Follow TDD with clear separation between **Acceptance Tests** and **Unit Tests**:

- **Acceptance Tests** (for example, `spec/acceptance/` in Ruby projects): cover `BR-*` behavioral requirements end-to-end from the outer public entry point.
- **Unit Tests** (for example, `spec/unit/` in Ruby projects): map 1-to-1 to behavioral classes/modules under `lib/`, testing isolated, in-memory behavior and avoiding unnecessary disk I/O.
- **Mandatory unit tests for new or split classes/modules**: whenever you create or split out any class or module that contains behavior (excluding pure methodless value objects such as bare `Data.define` or `Struct`), you **must** create its corresponding Unit Test file.
- **Public interface only**: exercise **public** methods with fine-grained inputs covering happy paths, boundary cases, and internal error branches. Never couple unit tests to `private` methods (for example, via `send`).

1. **RED.** Before changing production behavior for a small increment, run the relevant prepared Acceptance Tests and write/run a small batch of Unit Tests. Confirm a relevant assertion fails because the expected behavior is missing or wrong (a setup or syntax failure is not RED).
2. **GREEN.** Implement the smallest change that satisfies the tests and preserves approved contracts, then rerun the Unit Tests and selected Acceptance Tests.
3. **REFACTOR.** Clean up the code while keeping behavior unchanged and rerun affected tests.

Intermediate RED/GREEN runs during development do **not** require `capture --source`. Summarize the TDD steps, compatible local decisions, and the **Unit Testing Assessment** (or justified Not Applicable note) in the Implementation Record `summary`.

## Delivery

Once all required tests pass, run [Commit Gate](commit-gate.md) (`commit-source`) to run the test commands, capture logs, commit the slice-owned paths, and obtain `source` and `test_runs`. Then save `versions/<v>/implementation/<n>.json` **in one write** with `status: "ready_for_verification"`, `source`, `test_runs`, `changes`, and `summary` (and optional `structural_decisions` if you added or split internal classes or modules compared with the Approved Design, noting what changed and why in 1–2 sentences), and hand off to [Independent Verification](verification.md). Do **not** write `build-design.md` early during Implementation or TDD; it is generated only after Independent Verification returns `conformant`.
