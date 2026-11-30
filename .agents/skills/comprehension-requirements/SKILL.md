---
name: comprehension-requirements
description: Extract Behavioral Requirements from an Approved Design in the Comprehension Workflow and save their source references before test preparation.
metadata:
  internal: "true"
---

# Requirement Extraction

Read the [requirements artifact contract](../../../templates/artifact-contract.md#requirements). Use the [user's working language](../comprehension-workflow/references/implementation-workflow.md#language) for requirement descriptions. Confirm that the saved approval matches the original design file before extracting requirements.

1. Read the entire Approved Design. Use it as the sole authority for what the slice must do, including its significant architecture and responsibility boundaries.
2. Capture inputs and outputs, observable behavior, important branches and errors, state changes, and invariants at the level approved by the human. Give each requirement a stable ID and a source location that a verifier can find in the design. Keep the scope of each item small enough to verify.
3. Check the requirements against the design for omissions and changes in meaning. If a material ambiguity or contradiction makes faithful extraction impossible, record a [Design Defect](../../../templates/artifact-contract.md#design-defects-and-blocks) and follow the workflow back to Design Review.
4. Save the requirements with the Approved Design reference using the [artifact CLI](../comprehension-workflow/references/implementation-workflow.md#artifact-cli) `write` command. Check that source locations resolve, then hand the saved set to Test Preparation.

During independent verification, the verifier checks the extraction against the original design again.
