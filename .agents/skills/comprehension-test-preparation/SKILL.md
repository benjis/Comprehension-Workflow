---
name: comprehension-test-preparation
description: Prepare Acceptance Test intent and executable tests from saved Behavioral Requirements in the Comprehension Workflow, before implementing the selected slice.
metadata:
  internal: "true"
---

# Test Preparation

Read the Approved Design, requirements and [test plan artifact contract](../../../templates/artifact-contract.md#test-plan). Use the [user's working language](../comprehension-workflow/references/implementation-workflow.md#language) for test plan prose.

1. Use the [artifact CLI](../comprehension-workflow/references/implementation-workflow.md#artifact-cli) `write` command to save a Test Plan with a test intent for each requirement. Describe the setup, action and expected observable result when that makes the intent clearer. Include meaningful failure cases and invariants.
2. Prepare the executable Acceptance Tests using the target project's conventions. Update the plan with the actual file and case reference for each mapped test. Preserve the expected behavior as stated in the requirement.
3. If an executable test cannot cover a requirement, record the reason and the check the verifier should attempt. A planned check becomes evidence only after it is carried out and recorded.
4. Check that every requirement has an intent and either a test reference or an explicit gap. Confirm the mapped tests exist and save the prepared plan before changing implementation code.
