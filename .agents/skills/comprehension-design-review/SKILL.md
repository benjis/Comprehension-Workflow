---
name: comprehension-design-review
description: Present and record the human design decision in the Comprehension Workflow. Use when a saved Implementation Slice Design needs review, feedback, approval, or rejection.
metadata:
  internal: "true"
---

# Design Review

Read the [Human Decision Gate](references/human-decision-gate.md) and the [artifact contract](../../../templates/artifact-contract.md#design-and-review). Follow the [Artifact CLI instructions](../comprehension-workflow/references/implementation-workflow.md#artifact-cli).

When introducing a new or revised draft, point the developer to the parts that carry the decision. Highlight the important responsibilities, data guarantees, and business outcomes when they apply. Call out material assumptions, proposed abstractions, and trade-offs. If the developer supplied a design, show where the draft carries those choices forward. Use the [design self-review checks](../comprehension-design/references/design-standard.md#6-human-comprehension-self-review) to guide that reading of the saved draft.

1. Read and hash the exact saved draft. Use `review VERSION` to check the review and its Policy Snapshot. Preserve a mismatched record and report the integrity error. If a checked decision already exists, resume from it.
2. Read `resume` before opening or reopening a review. If it reports legacy `unanswered_clarifications`, read the questions from those paths and answer them before opening another review. Use `write` to add the actual `answer` to each existing record and give the human the explanation. Only these historical records use the existing answer path. For a pending design, use the [B3 assessment procedure](../comprehension-workflow/references/implementation-workflow.md#logical-block-recommendations) and `prepare-focus-review VERSION SHA ASSESSMENTS_FILE` only when no usable active Basis exists. Use checked assessments and the frozen Policy. If a prerequisite is missing, report it and offer the draft for reading while resolving it.
3. Tell the human they can annotate targets as they read, then choose a decision and click **Submit Review**. Saving an annotation keeps it in the browser until submission. Run `serve-review VERSION SHA --open` in a runner that supports a long-running command. Share the URL printed on stderr if the opener fails. Treat the decision as pending work. If the runner yields a session handle, wait on that same handle using its supported mechanism. Use normal blocking or bounded waits within the runner's actual limits, with no short retry cap, busy polling, or unrelated work while waiting. A casual chat message does not supply a browser decision.
4. When the command returns, read stdout and check `resume`. Follow the saved state if stdout is unavailable. After saved approval, follow [After Design Approval](#after-design-approval). Continue to the next permitted phase regardless of the proposal. For `design / revise`, read the saved `feedback` or `rejection` decision and use the [Design phase](../comprehension-design/SKILL.md#revising-a-reviewed-draft) to produce and present the next draft. Include clarification answers in the revised Markdown. If the workflow already progressed, continue from the reported phase.
5. If waiting was interrupted, check `resume` before starting another server. Reuse the existing review session if it is still available. If it has stopped and the decision is still pending, reopen the same checked Design and Basis. If a different current Focus Selection blocks approval, give its digest and get explicit authorization before relaunching with `--replace EXPECTED_SELECTION_SHA256`. If Focus was saved but approval publication failed, retry the same choices without replacement once that Selection is current.

## After Design Approval

1. Look for reusable developer feedback from the completed review cycle. Follow `supersedes` from the approved review through the revisions that led to it. When a link points at a decision, use that decision and its review to continue. Stop at a previous approval or the end of the available history. Read submitted annotations, overall feedback, rejection reasons, and any saved `clarifications/` for those versions. Resolve an annotation against the version and digest it refers to. Include the saved approval response and any explicit developer feedback from the current discussion. Use only feedback you can trace to the developer.
2. Identify feedback that describes how the developer prefers to understand future designs. A preference for compact field tables can apply across projects. A correction requiring sender-level FIFO changes the business contract for the current design. Keep that correction in the design. A single explicit preference can be enough when its broader use is clear.
3. When the Personal Policy is unset, continue with defaults. If configured, run `personal-policy design` to compare the feedback with `policies/design.md`. Report a configured-package error and continue the handoff. Skip the proposal if the preference is unclear, specific to the slice, already covered, or previously declined in this review. Use the [shared Personal Policy procedure](../comprehension-workflow/references/personal-comprehension-policy.md#grow-a-personal-policy) for a worthwhile change. Show the source feedback, proposed rule and reason, target, operation, and exact diff. Include a short Prefer / Avoid example or exception when it clarifies the rule. For example, after the developer asks for compact field tables, propose field, type, and meaning columns in place of repeated paragraphs. Keep a representative value when it explains a non-obvious guarantee.
4. Offer Accept, Edit / Clarify, Decline, or Skip. Apply only after separate approval of the exact policy edit. Continue downstream without waiting for a policy decision. Skip a suggestion already handled in the conversation. An accepted update applies to future drafts. Keep the Approved Design and its downstream records as saved.

## Before ending a turn

If the runner cannot keep waiting, check `resume` immediately before replying. For a pending decision with a live review, say in the user's language:

> The Design Review is waiting for your decision. Please submit your review in the browser. If I don't continue automatically, return to this conversation and say **“Resume Comprehension Workflow”**. I'll continue from the saved state.

If the browser session has stopped, explain that the same instruction will reopen the pending review. If approval, feedback, or rejection has already been saved and you cannot continue, tell the human it was recorded and give the same **Resume Comprehension Workflow** instruction. A saved submission does not require resubmission.

Use the lower-level `decision` command for an explicit text-only decision. Follow [After Design Approval](#after-design-approval) when that command saves approval. A revised draft requires a new review and its own typed Basis.
