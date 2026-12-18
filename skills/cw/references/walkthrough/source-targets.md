# Walkthrough source targets

Use the same Quality Standard at each scale. Read the requested source first, then retrieve only the context that helps explain it. Prefer local source and tests. Consult external documentation only when needed for a dependency or language feature, and distinguish that documentation from the behavior of this project. When selecting a single representative happy-path test for **Two-Phase Capture**, prefer end-to-end Acceptance Tests over heavily mocked Unit Tests; if no runnable test exercises the target or the target is a historical revision, use **Static Fallback**.

## File

Read the file and identify its main responsibility, important components, and important inputs and outputs. Trace the principal calls into related components when they affect results or side effects. For runtime capture, pick 1 happy-path test exercising the file's primary entry point. Use a compact list of significant operations for a substantial file.

## Method or function

Locate the actual definition and read its owning scope. Check callers and callees that determine input guarantees, return meanings, mutations, or error handling. Start with the exact signature where available and walk through the significant branches and edge cases. Pick 1 happy-path test that invokes the method directly or through its caller, or use a worked input under **Static Fallback** when no runnable test exists.

## Selected code

Start with the selected lines. Expand only into the enclosing operation, data definitions, or calls needed to explain them. If the user pasted a fragment, distinguish the supplied text from any separately located source. State missing context and explain the supported portion; use **Static Fallback** if the fragment cannot be bound to a runnable local test.

## Git commit

Resolve the requested ref to a full commit ID with `git rev-parse --verify --end-of-options "$ref^{commit}"`. Inspect the commit using `git show --no-ext-diff --no-textconv` with that ID. For a merge, identify the parent or parent comparison being used. Read exact revised or parent source with `git show COMMIT:path` when surrounding context matters. Explain the consequential before and after behavior, contracts, or assumptions. Treat the message and tests as evidence of intent when applicable. Use the commit's source for the explanation; if the commit differs from the current working tree, use **Static Fallback** rather than instrumenting mismatched working files.

## Git diff

State which comparison you are using. Resolve commit refs before using them. Use `git diff --no-ext-diff --no-textconv` with the arguments for the requested comparison.

| Requested view | Difference to inspect |
| --- | --- |
| Unstaged working tree | Index to working tree, with no revision arguments |
| Staged changes | HEAD to index, with `--cached` |
| All working changes against HEAD | `HEAD` to working tree, with `HEAD` and separate untracked-file inspection if relevant |
| Branch or commit endpoints | `A B` for the two specified trees |
| Branch changes since the merge base | `A...B`, when the developer requests a merge-base comparison |

Preserve direction, baseline, and path scope. For a substantial change, start with the component relationships or flow that changed. Then explain important changes in place. Expand context from the matching trees or index. Use `git show :path` for staged source rather than treating the working copy as staged. When working tree edits are dirty or historical diffs are inspected, use **Static Fallback**.

## Implementation Slice

When a slice is requested (or `cw walkthrough` is invoked with no target after verification), use the available `.comprehension-workflow/implementation-slices/SLICE_ID/` records. If the Artifact CLI is available, read checked `status` for the active slice. Read the identified design and approval, Behavioral Requirements, implementation record, relevant tests, and matching Verification Report as available. Use `completion.json` to identify a finished attempt when present. For a live or incomplete slice, explain its available source and state what has been verified.

For recorded source, check the actual Source Identity before quoting or relating verification to the code. For `git_commit`, read the recorded tree with `git show COMMIT:path`. Leave the working tree in place. If recorded bytes are inaccessible, identify the unavailable source and label any explanation of current source with its own context. Bind verification claims to the checked attempt and Source Identity. When the current working tree matches the verified `As-Built` slice, select 1 representative end-to-end Acceptance Test from the slice's Test Plan for **Two-Phase Capture**; otherwise use **Static Fallback**.

Compare actual behavior with the Approved Design where available. Point out code details the design left open, apparent divergences, and tests that exercise the approved behavior. With partial records, use accessible source and clarify the limits.
