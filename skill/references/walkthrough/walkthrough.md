# Comprehension Walkthrough

Use the [Walkthrough Quality Standard](standard.md) and [source target guide](source-targets.md). Begin with the source the developer requested. Ask one focused question only when a consequential ambiguity prevents you from identifying the target or its source version.

1. Identify and read the actual source. Inspect nearby contracts, callers/callees, and tests only as needed. For a commit, diff, or verified slice, identify the revision or comparison before drawing conclusions.
2. Load optional personal explanation preferences using the [Personal Comprehension Policy guide](../personal-comprehension-policy.md#load-preferences-on-entry-to-a-phase). If `interact walkthrough` already returned `policy`, use its preloaded `rules` and `errors` directly without running `personal-policy walkthrough` again; otherwise run the standalone `walkthrough` policy command. Report any configured-package errors.
3. Reply **directly in chat** (~1–1.5 screens) following the Debugger-Style structure in [Walkthrough Quality Standard](standard.md): 3–5 high-value breakpoints, 1 concrete happy-path **State-Delta Table**, 15–30 line focused excerpts with inline comments placed **directly above** key lines, 1 optional `<details>` edge path / gotchas block, and 2–3 specific **Step Into** follow-up targets.
4. Keep project source code **read-only by default** and do **not** write walkthrough Markdown files to disk unless the developer explicitly asks to export or share the walkthrough:
   - **Opt-in export only**: When explicitly requested, save to `.comprehension-workflow/implementation-slices/<slice-id>/walkthroughs/<slug>.md` (active slice) or `.comprehension-workflow/walkthroughs/<slug>.md` (standalone) with a brief `Target`, `Source Commit / Ref`, and `Generated At` header.
   - Source edits, test edits, comments in files, workflow artifact mutations, commits, branch changes, and policy edits require separate authorization. If the developer requests a refinement of an active Workflow slice, return to Workflow's [Refine procedure](../implementation/refine.md).

## Learn from reusable feedback

When the developer says `cw learn` about walkthrough feedback, or offers a reusable preference during a walkthrough, use the shared [Personal Policy Growth procedure](../personal-comprehension-policy.md#grow-a-personal-policy) for `policies/walkthrough.md`. Offer a proposal only when the feedback supports a reusable preference, and apply only after separate, explicit approval of the exact edit.
