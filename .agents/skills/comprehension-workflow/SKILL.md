---
name: comprehension-workflow
description: Start or resume the Comprehension Workflow for a selected Implementation Slice. Use when the user asks to run this workflow, continue a saved slice, or decide on its pending design.
metadata:
  internal: "true"
---

# Implementation Workflow

1. Read the [workflow guide](references/implementation-workflow.md). Identify the target project, whether the user wants to create or resume, and the selected slice. Ask when multiple matches leave the choice unclear.
2. For a new slice, choose a readable ID and follow [source workspace preparation](references/implementation-workflow.md#source-workspace) before using `create` with the goal and scope. Use `resume` in the checkout that holds an existing slice's records. On an integrity error, preserve the history and identify which original record needs to be restored.
3. Load the instructions for that action using the guide's phase table. Check each phase's saved output before advancing. At Design Review, follow the wait and recovery instructions in the Design Review Skill. At `verification / record_completion`, present the current verified implementation and follow [Verified Implementation Review](references/implementation-workflow.md#verified-implementation-review). Save Completion when the developer chooses Finish. Use [Interactive Completion Review](references/implementation-workflow.md#interactive-completion-review) only when the developer requests the existing walkthrough.
4. Treat **Resume Comprehension Workflow** as a request to continue the saved workflow. Reuse the project and slice already identified in the conversation. If that context is unavailable, inspect the current project's saved slices, reuse a uniquely identifiable active slice, and ask only if the choice remains ambiguous. Run `resume` for that project and slice before starting or repeating work.
