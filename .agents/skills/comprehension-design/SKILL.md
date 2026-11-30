---
name: comprehension-design
description: Draft or revise an Implementation Slice Design for the Comprehension Workflow. Use when that workflow enters Design for a selected slice, including after rejection or a recorded design defect.
metadata:
  internal: "true"
---

# Design

Read the [design and writing standard](references/design-standard.md) before writing. Use the [design draft template](../../../templates/design-draft.md) and the [design artifact contract](../../../templates/artifact-contract.md#design-and-review).

1. Read the slice goal and scope, relevant repository context, and any decision or defect that calls for a revision. Inspect enough of the existing system to make the proposed responsibilities, behavior and integration points concrete.
2. Write the complete design in the [user's working language](../comprehension-workflow/references/implementation-workflow.md#language), in the order required by the standard. Explain why significant decisions matter and show the main paths and failure cases as structured behavioral pseudocode. Surface material open decisions for discussion.
3. Review the draft against the full standard. Save the exact body under its design version with the [artifact CLI](../comprehension-workflow/references/implementation-workflow.md#artifact-cli) `draft` command, then hand that file to Design Review for presentation. Keep previous versions and their records available.

The saved draft is the input to Design Review. A material open decision must be resolved in the draft before it can become the implementation contract.
