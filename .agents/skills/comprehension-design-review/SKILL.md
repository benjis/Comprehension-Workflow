---
name: comprehension-design-review
description: Present and record the human design decision in the Comprehension Workflow. Use when a saved Implementation Slice Design needs review, clarification, approval, or rejection.
---

# Design Review

Read the [full Human Decision Gate](references/human-decision-gate.md) and the [design and review artifact contract](../../../templates/artifact-contract.md#design-and-review). Use the [artifact CLI](../comprehension-workflow/references/implementation-workflow.md#artifact-cli) commands `review`, `write` for clarifications, and `decision` for explicit approval or rejection. Use the SHA-256 from the actual presentation as the `decision` argument.

1. Read the saved draft and compute the SHA-256 of its exact file bytes. If a review record exists, check it against the draft. Preserve the saved record and report a block on mismatch. If a valid decision already exists, use it to resume the workflow. When starting a new review, save the review record and present the full contents of the matching file with the three choices in the Human Decision Gate. Use the native single-choice UI when available and collect any missing question or rejection reason in a follow-up. Otherwise use the three-option textual fallback.
2. On clarification, prepare an answer and save the question and answer against that same review. Send the answer and present the three choices again. If a material point remains open, discuss it in this state. If the draft is revised, save and present the new exact content before accepting a decision on it.
3. Before accepting an explicit approval or a rejection with a meaningful reason, confirm the reply applies to the exact presented draft. Recompute the file hash and match it against the pending review. If the association is unclear, present the exact draft again and ask for a decision tied to it.
4. If an approval would leave a material design decision open, resolve it with the human in Design Review and present a complete draft for a new decision. Otherwise, save and check the explicit decision record. On approval, the referenced file becomes the Approved Design and Requirement Extraction starts automatically. On rejection, use the saved reason to return to Design and prepare a new version.

When resuming a pending review, use the saved reference to identify the draft. If the prior presentation cannot be established from the available conversation, present the same draft again before taking a decision. Ordinary clarification keeps the existing design version.
