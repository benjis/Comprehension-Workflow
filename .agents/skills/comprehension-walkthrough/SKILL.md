---
name: comprehension-walkthrough
description: Explain actual source on demand. Use for a source file, method, selected code, Git commit or diff, or an Implementation Slice. Works in an ordinary project and during Workflow Review / Explain.
metadata:
  internal: "true"
---

# Comprehension Walkthrough

Use the [Walkthrough Quality Standard](references/walkthrough-standard.md) and [source target guide](references/source-targets.md). Begin with the target the developer supplied. An ordinary code walkthrough starts without a slice, approval, verification report, or focus selection. Ask one focused question only when a consequential ambiguity prevents you from identifying the target or its source version.

1. Identify and read the actual source. Inspect the nearby contracts, relevant callers or dependencies, and tests as needed. For a commit, diff, or verified slice, identify the revision or comparison before drawing conclusions.
2. Load optional personal explanation preferences using the [Personal Comprehension Policy guide](../comprehension-workflow/references/personal-comprehension-policy.md#load-preferences-on-entry-to-a-phase). Run `ruby <skill-root>/runtime/bin/comprehension-personal-policy --project PROJECT walkthrough` for an installed Skill. In the development checkout use `bin/comprehension-personal-policy`. This reads only `policies/walkthrough.md`. An unset policy uses the Quality Standard silently. Report a configured-package error and explain from the standard. If the policy command cannot run, report that only when a policy was requested or configured.
3. Explain in the conversation using the host's native source and diff links, short excerpts, and the simplest useful example or visual. Start at the requested scale and follow the developer's questions into deeper detail. Use source facts, tests, Approved Design, documented intent, and inference with the distinctions in the standard.
4. Keep the walkthrough read-only by default. Present any explanatory annotations in the response. Source edits, test edits, comments in files, workflow writes, commits, branch changes, and policy edits require separate authorization. If the developer requests a refinement of an active Workflow slice, return to Workflow's existing Refine and Independent Re-verification procedure. For a standalone project, use the host's ordinary editing workflow after authorization. Use conversation output by default. An existing Completion Walkthrough or a saved document is optional when requested. End naturally without a comprehension sign-off.

## Learn from reusable feedback

After a meaningful clarification or when the developer concludes the walkthrough, consider an optional [Personal Policy proposal](../comprehension-workflow/references/personal-comprehension-policy.md#grow-a-personal-policy) for `policies/walkthrough.md`. Use the same `propose` and `apply` commands for Add, Clarify, Replace, Consolidate, and Retire. Check the existing policy first. A request for small input/output examples for unfamiliar constructs may be reusable. A question about a specific construct is evidence of exposure and does not establish a lasting preference or mastery.

Offer a proposal only when feedback supports a useful change. Accept, Edit / Clarify, Decline, or Skip can occur independently of ending the walkthrough. Apply only after separate, explicit approval of the exact edit. An explanation request supplies no permission to modify files.
