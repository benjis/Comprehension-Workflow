# Human Decision Gate — Design Review

Every Implementation Slice Design presented for human approval must end with an explicit decision request.

The human must be offered exactly three primary actions:

### 1. Approve

The human accepts the presented design.

- Approval applies only to the exact displayed design version and content.
- Lock the approved design as the implementation contract.
- Continue automatically to the next workflow phase.
- Do not require the human to manually type or remember a version identifier.

### 2. Clarification Required

The human needs further explanation before making a decision.

- Accept a free-text question.
- Keep the design in its pending approval state.
- Explain the relevant concepts, design rationale, or behavior in clear, natural language.
- Do not automatically reject the design or generate a new version.
- Allow follow-up questions until the human is ready to decide.
- After clarification, present the same decision options again.

If clarification reveals a need for material changes to approved design intent, offer a design revision rather than silently modifying the design.

Non-material editorial improvements may be applied to the pending draft without increasing the major design version, but the final approval must always reference the exact latest content.

### 3. Reject with Reason

The human does not accept the proposed design.

- Require a meaningful free-text reason.
- Record the rejection against the exact reviewed design.
- Return to the Design stage.
- Use the feedback to prepare a revised design version.
- Present the revised design for another human decision.
- Never treat rejection as permission to implement.

### Interaction Requirements

Use the prepared Design Review HTML as the primary surface. Open it with the one-shot review server and wait for the command to finish.

Provide three mutually exclusive options:

- Approve
- Clarification Required
- Reject with Reason

Present these options in the [user's working language](../../comprehension-workflow/references/implementation-workflow.md#language). Keep their meanings distinct. For approval or rejection, store the canonical decision value and the human response as received.

Require free-text input for rejection.

Allow free-text questions for clarification.

Instruct the human to choose in the browser and click **Submit Review**. Read the committed result and check Workflow status when the command exits. The human can complete the interaction in the browser.

For historical text-only reviews, use the existing explicit textual decision route. If a typed review lacks a required artifact, report the missing prerequisite.

### Decision Integrity

- Never infer approval from silence, vague agreement, or a clarification response.
- Never advance beyond the approval gate without an explicit approval decision.
- Bind every decision to the correct slice, design version, and exact reviewed content.
- Do not silently alter a design after approval.
- Do not generate a new design version for ordinary clarification.
- Preserve the pending decision across conversation restarts.
- Keep UI presentation separate from workflow state transitions.

### Human Interaction Principle

Human interaction should occur at meaningful decision points, not after every automated operation.

**The purpose of the decision gate is to make human intent explicit while minimizing unnecessary interruption and cognitive load.**
