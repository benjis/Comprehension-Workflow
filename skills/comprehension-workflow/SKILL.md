---
name: comprehension-workflow
description: Start or resume the Comprehension Workflow for a selected Implementation Slice. Use when the user asks to run this workflow, continue a saved slice, or decide on its pending design.
---

# Implementation Workflow

1. Read the [workflow guide](references/comprehension-workflow/references/implementation-workflow.md). Identify the target project, whether the user wants to create or resume, and the selected slice. Ask when multiple matches leave the choice unclear.
2. For a new slice, choose a readable ID and follow [source workspace preparation](references/comprehension-workflow/references/implementation-workflow.md#source-workspace) before using `create` with the goal and scope. Use `resume` in the checkout that holds an existing slice's records. On an integrity error, preserve the history and identify which original record needs to be restored.
3. Load the instructions for that action using the guide's phase table. After each phase, check its saved output and follow the guide to the next phase. At Design Review, follow the wait and recovery instructions in the Design Review Skill. After technical Completion, run `resume` and follow [Interactive Completion Review](references/comprehension-workflow/references/implementation-workflow.md#interactive-completion-review) for the saved human-review action. Technical Completion alone does not end this handoff.
4. Treat **Resume Comprehension Workflow** as a request to continue the saved workflow. Reuse the project and slice already identified in the conversation. If that context is unavailable, inspect the current project's saved slices, reuse a uniquely identifiable active slice, and ask only if the choice remains ambiguous. Run `resume` for that project and slice before starting or repeating work.

Run the [bundled Artifact CLI](runtime/bin/comprehension-artifacts) with Ruby 3.3. Locate it relative to this Skill entry and pass the target project and slice explicitly. See the guide for the full command.
