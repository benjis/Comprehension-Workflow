# Changelog

## 0.2.1

- Design Review waits for the human decision whenever the Agent's runner supports it. If the turn must end, the Agent checks the saved state and tells the human to say **Resume Comprehension Workflow**.
- Browser confirmations identify what was saved after approval, rejection, or a clarification question. They explain how to resume if the Agent has stopped.
- `status` and `resume` now list unanswered clarification records while a decision is pending. If the original command output was lost, the Agent can continue from the saved decision or reopen the pending review using the same Design and Focus Basis.
- Added regression coverage for lost command output, interrupted reviews, the approval guard, and release packaging.
