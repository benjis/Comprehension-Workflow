# Changelog

## 0.3.1

- Install the self-contained Comprehension Workflow Skill directly with `npx skills add benjis/Comprehension-Workflow`. The package includes the Ruby Controller, templates, policies, and both review pages.
- Use project-level or global installation with Skills CLI. Link and copy modes are covered by installation tests. Individual agents' full workflow compatibility has yet to be verified.
- If you installed 0.3.0 with `bin/release`, follow the README migration steps before installing into the same scope.
- Maintainers can prepare and publish releases with `bin/manage-release`. The release guide covers validation, manual publication, and recovery.

## 0.3.0

- Open the interactive Completion Review by default after Technical Completion. The static walkthrough remains available for offline reading.
- Track Human Comprehension sign-off separately from Functional Conformance and Comprehension Delivery. Resume from saved sign-off, pending feedback, or clarification even if the original command output was lost.
- Save clarification answers and reopen the same review. Browser confirmations explain how to resume if the Agent's turn ended.
- Accept feedback on valid walkthroughs with explicit explanation gaps. Preserve technical Completion for historical slices without a usable walkthrough.

## 0.2.1

- Design Review waits for the human decision whenever the Agent's runner supports it. If the turn must end, the Agent checks the saved state and tells the human to say **Resume Comprehension Workflow**.
- Browser confirmations identify what was saved after approval, rejection, or a clarification question. They explain how to resume if the Agent has stopped.
- `status` and `resume` now list unanswered clarification records while a decision is pending. If the original command output was lost, the Agent can continue from the saved decision or reopen the pending review using the same Design and Focus Basis.
- Added regression coverage for lost command output, interrupted reviews, the approval guard, and release packaging.
