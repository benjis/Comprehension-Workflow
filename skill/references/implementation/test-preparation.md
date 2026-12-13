# Test Preparation

Read the Approved Design, requirements, and [test plan artifact contract](../../../templates/artifact-contract.md#test-plan). Use the [user's working language](../implementation-workflow.md#language) for test plan prose.

1. Identify an acceptance criterion for each Behavioral Requirement ID (`BR-*`). Describe the setup, action, and expected observable result, including relevant boundary cases, failure cases, and invariants.
2. Write the executable Acceptance Tests before implementing the corresponding behavior (for example, under `spec/acceptance/` in Ruby projects), verifying end-to-end contracts from the outer public entry point. Use the target project's tools and conventions and preserve the approved expectations in each assertion.
3. If an executable test cannot cover a requirement, record an explicit `gap` with `reason` and `planned_check`.
4. Confirm every requirement has an intent and either an existing test reference or an explicit gap. Save the complete Test Plan **in one write** using `write` with `prepared_at` set to the current ISO 8601 timestamp, then hand off to [Implementation](implementation.md). Unit Tests are written during Implementation before their corresponding changes.
