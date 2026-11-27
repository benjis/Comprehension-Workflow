---
name: comprehension-design-review
description: Present and record the human design decision in the Comprehension Workflow. Use when a saved Implementation Slice Design needs review, clarification, approval, or rejection.
---

# Design Review

Read the [Human Decision Gate](references/human-decision-gate.md) and the [artifact contract](../../../templates/artifact-contract.md#design-and-review). Follow the [Artifact CLI instructions](../comprehension-workflow/references/implementation-workflow.md#artifact-cli).

1. Read and hash the exact saved draft. Use `review VERSION` to check the review and its Policy Snapshot. Preserve a mismatched record and report the integrity error. If a checked decision already exists, resume from it.
2. If the saved review has a clarification request with no answer, process it before presenting another review. For the current pending design, use the [B3 assessment procedure](../comprehension-workflow/references/implementation-workflow.md#logical-block-recommendations) and `prepare-focus-review VERSION SHA ASSESSMENTS_FILE` if there is no usable active Basis. Use checked assessments and the frozen Policy. If a prerequisite is missing, report it and offer the draft for reading while resolving it.
3. Tell the human the review will open in the browser and ask them to choose a decision and click **Submit Review** there. Run `serve-review VERSION SHA --open` with the execution tool's long-running session support. Keep the command running and wait for it to finish. If the opener fails, give the human the loopback URL printed on stderr. A casual chat message does not supply a browser decision.
4. Read the committed result from stdout and verify the authoritative Workflow state. On `approved`, continue to Requirement Extraction. On `rejected`, use the recorded reason to revise the Design and prepare a new review. On `clarification_required`, answer the question and complete its existing artifact with the actual `answer` using `write` at the returned path. Give the human the explanation, then open another review when ready. Ordinary clarification keeps the same draft and Basis.
5. If the session was interrupted, check the saved state before restarting. If a different current Focus Selection blocks approval, give its digest and get explicit authorization before relaunching with `--replace EXPECTED_SELECTION_SHA256`. If Focus was saved but approval publication failed, retry the same choices without replacement once that Selection is current.

Use the lower-level `decision` and clarification commands for historical text-only workflows. A material draft revision requires a new review and its own typed Basis.
