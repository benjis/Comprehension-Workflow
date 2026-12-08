---
name: comprehension-test-preparation
description: Prepare Acceptance Test intent and executable tests from saved Behavioral Requirements in the Comprehension Workflow, before implementing the selected slice.
metadata:
  internal: "true"
---

# Test Preparation

Read the Approved Design, requirements and [test plan artifact contract](../../../templates/artifact-contract.md#test-plan). Use the [user's working language](../comprehension-workflow/references/implementation-workflow.md#language) for test plan prose.

1. Use the [artifact CLI](../comprehension-workflow/references/implementation-workflow.md#artifact-cli) `write` command to save a Test Plan with an acceptance criterion for each requirement. Link each intent to its Behavioral Requirement IDs. Describe the setup, action, and expected observable result. Include relevant boundary cases, failure cases, and invariants.
2. Write the executable Acceptance Tests before implementing the corresponding behavior. Use the target project's tools and conventions. Update the plan with the file and case reference for each test. Preserve the approved expectation in each assertion.
3. If an executable test cannot cover a requirement, record the reason and the check the verifier should attempt. A planned check becomes evidence only after it is carried out and recorded.
4. Check that every requirement has an intent and either a test reference or an explicit gap. Confirm the mapped tests exist and save the prepared plan before changing implementation code. Hand the prepared suite to the [Implementation TDD cycle](../comprehension-workflow/references/implementation-workflow.md#test-driven-development) for reuse. Unit Tests are written during Implementation before their corresponding changes.
