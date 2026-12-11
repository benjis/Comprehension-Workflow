# Comprehension Walkthrough

Use the [Walkthrough Quality Standard](standard.md) and [source target guide](source-targets.md). Begin with the source the developer requested. Ask one focused question only when a consequential ambiguity prevents you from identifying the target or its source version.

1. Identify and read the actual source. Inspect the nearby contracts, relevant callers or dependencies, and tests as needed. For a commit, diff, or verified slice, identify the revision or comparison before drawing conclusions.
2. Load optional personal explanation preferences using the [Personal Comprehension Policy guide](../personal-comprehension-policy.md#load-preferences-on-entry-to-a-phase). Run the standalone `walkthrough` policy command. Use the full four-section default in the [Walkthrough Quality Standard](standard.md) when no policy applies, or trim/customize the presentation according to `policies/walkthrough.md`. Report any configured-package errors.
3. Explain in the conversation following the four-section structure (Global Mental Model, Data Transformation Trace with concrete happy/error inputs, Annotated Code Walkthrough with native source/diff links, and Comprehension Gotchas). Explicitly label deduced examples as **Illustrative** vs. **Real test fixture** or **Executed trace**.
4. Keep the walkthrough read-only by default. Present any explanatory annotations in the response. Source edits, test edits, comments in files, workflow writes, commits, branch changes, and policy edits require separate authorization. If the developer requests a refinement of an active Workflow slice, return to Workflow's [Refine procedure](../implementation/refine.md). For a standalone project, use the host's ordinary editing workflow after authorization. Use conversation output by default. Save a document when the developer requests one.

## Learn from reusable feedback

When the developer says `cw learn` about walkthrough feedback, or offers a reusable preference during a walkthrough, use the shared [Personal Policy Growth procedure](../personal-comprehension-policy.md#grow-a-personal-policy) for `policies/walkthrough.md`. A request for small input/output examples for unfamiliar constructs may be reusable. A question about a specific construct is evidence of exposure and does not establish a lasting preference or mastery.

Offer a proposal only when the feedback supports a useful change. Apply only after separate, explicit approval of the exact edit.
