---
name: comprehension-design-review
description: Present and record the human design decision in the Comprehension Workflow. Use when a saved Implementation Slice Design needs review, feedback, approval, or rejection.
metadata:
  internal: "true"
---

# Design Review

Read the [Human Decision Gate](references/human-decision-gate.md) and the [artifact contract](../../../templates/artifact-contract.md#design-and-review). Follow the [Artifact CLI instructions](../comprehension-workflow/references/implementation-workflow.md#artifact-cli).

1. Read and hash the exact saved draft. Use `review VERSION` to check the review and its Policy Snapshot. Preserve a mismatched record and report the integrity error. If a checked decision already exists, resume from it.
2. Read `resume` before opening or reopening a review. If it reports legacy `unanswered_clarifications`, read the questions from those paths and answer them before opening another review. Use `write` to add the actual `answer` to each existing record and give the human the explanation. Only these historical records use the existing answer path. For a pending design, use the [B3 assessment procedure](../comprehension-workflow/references/implementation-workflow.md#logical-block-recommendations) and `prepare-focus-review VERSION SHA ASSESSMENTS_FILE` only when no usable active Basis exists. Use checked assessments and the frozen Policy. If a prerequisite is missing, report it and offer the draft for reading while resolving it.
3. Tell the human they can annotate targets as they read, then choose a decision and click **Submit Review**. Saving an annotation keeps it in the browser until submission. Run `serve-review VERSION SHA --open` in a runner that supports a long-running command. Share the URL printed on stderr if the opener fails. Treat the decision as pending work. If the runner yields a session handle, wait on that same handle using its supported mechanism. Use normal blocking or bounded waits within the runner's actual limits, with no short retry cap, busy polling, or unrelated work while waiting. A casual chat message does not supply a browser decision.
4. When the command returns, read stdout and check `resume`. Follow the saved state if stdout is unavailable. Continue automatically to the next permitted phase after approval. For `design / revise`, read the saved `feedback` or `rejection` decision and use the [Design phase](../comprehension-design/SKILL.md#revising-a-reviewed-draft) to produce and present the next draft. Include clarification answers in the revised Markdown. If the workflow already progressed, continue from the reported phase.
5. If waiting was interrupted, check `resume` before starting another server. Reuse the existing review session if it is still available. If it has stopped and the decision is still pending, reopen the same checked Design and Basis. If a different current Focus Selection blocks approval, give its digest and get explicit authorization before relaunching with `--replace EXPECTED_SELECTION_SHA256`. If Focus was saved but approval publication failed, retry the same choices without replacement once that Selection is current.

## Before ending a turn

If the runner cannot keep waiting, check `resume` immediately before replying. For a pending decision with a live review, say in the user's language:

> The Design Review is waiting for your decision. Please submit your review in the browser. If I don't continue automatically, return to this conversation and say **“Resume Comprehension Workflow”**. I'll continue from the saved state.

If the browser session has stopped, explain that the same instruction will reopen the pending review. If approval, feedback, or rejection has already been saved and you cannot continue, tell the human it was recorded and give the same **Resume Comprehension Workflow** instruction. A saved submission does not require resubmission.

Use the lower-level `decision` command for an explicit text-only decision. A revised draft requires a new review and its own typed Basis.
