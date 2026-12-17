# Requirement Extraction

Read the [requirements artifact contract](../../../templates/artifact-contract.md#requirements). Use the [user's working language](../implementation-workflow.md#language) for requirement descriptions. Confirm that the saved approval matches the original design file before extracting requirements.

1. Read the entire Approved Design — including both the visible human sign-off sections and all collapsed `<details>Agent Guardrails: ...</details>` blocks (`Out of Scope`, `Technical-Defensive Edge Cases`, `Detailed Schemas`). Collapsed `Agent Guardrails` blocks are folded for human reading ergonomics, **not** optional; treat them as binding parts of the Approved Design contract.
2. Capture inputs and outputs, observable behavior, important branches and errors, state changes, and invariants at the level approved by the human. Give each requirement a stable ID (`BR-001`, ...) and a `design_location` formatted as `"Section Heading — short quote"` from the Approved Design Markdown so a verifier can locate it directly without a separate index. Keep the scope of each item small enough to verify.
3. Check the requirements against the design for omissions and changes in meaning. If a material ambiguity or contradiction makes faithful extraction impossible, record a [Design Defect](../../../templates/artifact-contract.md#design-defects-and-blocks) and follow the workflow back to Design Review.
4. Save the requirements with the Approved Design reference using the [artifact CLI](../implementation-workflow.md#artifact-cli) `write` command. Check that source locations resolve, then hand the saved set to [Test Preparation](test-preparation.md).

During independent verification, the verifier checks the extraction against the original design again.
