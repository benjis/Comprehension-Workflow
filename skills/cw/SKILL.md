---
name: cw
description: Use Comprehension Workflow to design, implement, verify, explain source via runtime-grounded walkthroughs, or manage Personal Policy. Accepts status, design, implement, walkthrough, learn, policy, and version.
---

# Comprehension Workflow

With no subcommand or other request, show status using the same route as `cw status`. Starting a slice requires an explicit request to start design (`cw design`).

## Quick Route

Run `interact` first using Ruby 3.3 (`--slice SLICE` is optional when selecting or starting):

```sh
ruby "/absolute/path/to/installed/cw/runtime/bin/comprehension-artifacts" \
  --project PROJECT [--slice SLICE] interact [COMMAND [ARGS]]
```

Read any returned `next_guides` in parallel in one turn, and reuse any returned `policy` or `controller` state without re-running `resume` or `personal-policy`. Use the [interaction guide](references/interaction.md) for status display formatting, slice selection, and route details, and the [workflow guide](references/implementation-workflow.md) for phase exit conditions.

After human Design Approval, continue through Requirements, Test Preparation, test-driven Implementation, and Independent Verification. Stop for existing decisions and blockers. Present optional **Walkthrough / Explain**, **Refine**, and **Finish** when verification is current. Save Completion when the developer explicitly chooses Finish.
