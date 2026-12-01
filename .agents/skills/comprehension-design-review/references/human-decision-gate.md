# Human Decision Gate for Design Review

Use the prepared HTML as the primary review surface. Open it with the one-shot Design Review server and wait for the developer to submit a decision. Use the developer's [working language](../../comprehension-workflow/references/implementation-workflow.md#language) when discussing the review.

Developers can annotate a New Concept, Responsibility, Data Structure, Data Flow, Design Rationale, or Logical Block. The annotation action opens a side panel with the target ID and design excerpt. The developer can add, edit, and remove draft annotations while reading. The overview collects them near the final decision. Saving an annotation keeps it on the page until the developer submits the review.

Offer three decisions.

- **Approve Design** freezes the exact version and contents as the implementation contract. The developer must submit or explicitly discard any draft annotations before approving. Once approval is saved, continue to the next workflow phase.
- **Submit Feedback** keeps the overall approach and requests a minor revision. Require an annotation or overall feedback. Address each clarification in the revised draft and bring that version back for another human decision.
- **Reject with Reason** requests a major revision. Require the reason for rejecting the overall approach. The developer can include annotations as additional context. Bring the new draft back for another human decision.

Bind every decision to the slice, version, and digest that the developer reviewed. Save the explicit decision and submitted text. Use the saved decision on resume, and open the current pending draft if the browser session needs to be restarted. Require explicit approval of the current draft before advancing to requirements.
