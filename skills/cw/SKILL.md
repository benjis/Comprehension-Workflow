---
name: cw
description: Use Comprehension Workflow to check status, start or resume a slice, review designs, refine verified work, explain source on demand, or manage Personal Policy. Accepts cw subcommands and defaults to status.
---

# Comprehension Workflow

With no subcommand or other request, show status using the same route as `cw status`. Starting a slice requires an explicit request to start design or implementation.

## Quick Route

Run `interact` first using Ruby 3.3 (`--slice SLICE` is optional when selecting or starting):

```sh
ruby "/absolute/path/to/installed/cw/runtime/bin/comprehension-artifacts" \
  --project PROJECT [--slice SLICE] interact [COMMAND [ARGS]]
```

Read any returned `next_guides` in parallel in one turn, and reuse any returned `policy` or `controller` state without re-running `resume` or `personal-policy`. Use the [interaction guide](references/interaction.md) for status display formatting, slice selection, and route details, and the [workflow guide](references/implementation-workflow.md) for phase exit conditions.

After human Design Approval, continue through Requirements, Test Preparation, test-driven Implementation, and Independent Verification. Stop for existing decisions and blockers. Present optional **Walkthrough / Explain**, **Refine**, and **Finish** when verification is current. Save Completion when the developer explicitly chooses Finish.
