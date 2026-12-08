# Walkthrough source targets

Use the same Quality Standard at each scale. Read the requested source first, then retrieve only the context that helps explain it. Prefer local source and tests. Consult external documentation only when needed for a dependency or language feature, and distinguish that documentation from the behavior of this project.

## File

Read the file and identify its main responsibility, important components, and important inputs and outputs. Trace the principal calls into related components when they affect results or side effects. Use a compact list of significant operations for a substantial file.

## Method or function

Locate the actual definition and read its owning scope. Check callers and callees that determine input guarantees, return meanings, mutations, or error handling. Start with the exact signature where available and walk through the significant branches and edge cases. Use a worked input when it clarifies an outcome.

## Selected code

Start with the selected lines. Expand only into the enclosing operation, data definitions, or calls needed to explain them. If the user pasted a fragment, distinguish the supplied text from any separately located source. State missing context and explain the supported portion.

## Git commit

Resolve the requested ref to a full commit ID with `git rev-parse --verify --end-of-options "$ref^{commit}"`. Inspect the commit using `git show --no-ext-diff --no-textconv` with that ID. For a merge, identify the parent or parent comparison being used. Read exact revised or parent source with `git show COMMIT:path` when surrounding context matters. Explain the consequential before and after behavior, contracts, or assumptions. Treat the message and tests as evidence of intent when applicable. Use the commit's source for the explanation.

## Git diff

State which comparison you are using. Resolve commit refs before using them. Use `git diff --no-ext-diff --no-textconv` with the arguments for the requested comparison.

| Requested view | Difference to inspect |
| --- | --- |
| Unstaged working tree | Index to working tree, with no revision arguments |
| Staged changes | HEAD to index, with `--cached` |
| All working changes against HEAD | `HEAD` to working tree, with `HEAD` and separate untracked-file inspection if relevant |
| Branch or commit endpoints | `A B` for the two specified trees |
| Branch changes since the merge base | `A...B`, when the developer requests a merge-base comparison |

Preserve direction, baseline, and path scope. For a substantial change, start with the component relationships or flow that changed. Then explain important changes in place. Expand context from the matching trees or index. Use `git show :path` for staged source rather than treating the working copy as staged.

## Implementation Slice

When a slice is requested, use the available `.comprehension-workflow/implementation-slices/SLICE_ID/` records. If the Artifact CLI is available, read checked `status` for the active slice. Read the identified design and approval, Behavioral Requirements, implementation record, relevant tests, and matching Verification Report as available. Use `completion.json` to identify a finished attempt when present. For a live or incomplete slice, explain its available source and state what has been verified.

For recorded source, check the actual Source Identity before quoting or relating verification to the code. For `git_commit`, read the recorded tree with `git show COMMIT:path`. For `file_manifest`, use working bytes only when they match the recorded path and digest, or read the matching retained snapshot in place. For an archive, read the exact member to memory or stdout and check the recorded digest. Leave the working tree in place. If recorded bytes are inaccessible, identify the unavailable source and label any explanation of current source with its own context. Bind verification claims to the checked attempt and Source Identity.

Compare actual behavior with the Approved Design where available. Point out code details the design left open, apparent divergences, and tests that exercise the approved behavior. With partial records, use accessible source and clarify the limits. Previously generated explanations, focus selections, and Completion Walkthrough output are optional context.
