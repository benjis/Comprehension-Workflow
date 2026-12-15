# Design

Read the [Design Standard](standard.md) before writing. Use the [design draft template](../../../templates/design-draft.md) and the [design artifact contract](../../../templates/artifact-contract.md#design-and-review).

Before drafting or revising, run `personal-policy design` using the [Personal Comprehension Policy guide](../personal-comprehension-policy.md). Apply any returned preferences to the draft's presentation, terminology, and depth. If a preference conflicts with an approved requirement or explicit developer choice, keep the required behavior and explain the conflict.

## Initial Draft (`design / draft`)

1. Read the slice goal, scope, and relevant repository context.
2. Check for ambiguity or structural forks (such as script-style vs. object-oriented, or storage/API boundaries). If any material ambiguity exists, ask **1 short round of clarifying questions** in chat before drafting. If the developer already provided a rough design draft, build directly on it instead of starting from scratch.
3. Write the draft in the [user's working language](../implementation-workflow.md#language) following the [Design Standard](standard.md): pick the right Markdown primitive from the *Mental Model → Markdown Presentation* table, include a Mermaid diagram only when it adds structural clarity, use contract/decision tables for `Rules & Edge Cases` and `Trade-offs` (surfacing implicit behavioral decisions), and fold verbose payloads or secondary details into `<details>` blocks so the primary draft stays scannable (~1.5 screens). Remove unused template placeholders and omit `Trade-offs` only when the slice genuinely has no non-obvious trade-offs or implicit behavioral decisions.
4. Save the draft using the [artifact CLI](../implementation-workflow.md#artifact-cli) `draft` command. It automatically assigns the next integer version (`v1`, `v2`, ...) and saves `versions/vN/vN.md` with its SHA-256.
5. Hand off to [Design Review](review.md).

## Revising a Reviewed Draft (`design / revise`)

1. Read the saved decision (`feedback` in `resume`) or `design-defect.json` (`design_defect` in `resume`), and open the referenced `versions/vN/vN.md`.
2. Apply the requested changes directly to the Markdown draft while preserving unchanged approved behavior. Keep **Sketch & Data** free of method body implementations and premature private helpers.
3. Save the revised draft with the `draft` command to produce `versions/v(N+1)/v(N+1).md`. For `v2` and later, `draft` automatically includes `diff` (containing `diff` and `editor_command`) in its output — only run `diff` separately when comparing custom versions.
4. Present the revision in [Design Review](review.md) with the exact diff output, a 3-sentence summary, and the optional editor diff command.
