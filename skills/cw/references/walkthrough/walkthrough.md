# Comprehension Walkthrough

Use the [Walkthrough Quality Standard](standard.md) and [source target guide](source-targets.md). Begin with the source the developer requested (or the current slice's `As-Built` changes when `cw walkthrough` is invoked with no target). Ask one focused question only when a consequential ambiguity prevents you from identifying the target or its source version.

1. Identify and read the actual source. Inspect nearby contracts, callers/callees, and tests only as needed. For a commit, diff, or verified slice, reuse existing Design Skeleton / `As-Built` context and identify the revision or comparison before drawing conclusions.
2. Load optional personal explanation preferences using the [Personal Comprehension Policy guide](../personal-comprehension-policy.md#load-preferences-on-entry-to-a-phase). If `interact walkthrough` already returned `policy`, use its preloaded `rules` and `errors` directly without running `personal-policy walkthrough` again; otherwise run the standalone `walkthrough` policy command. Report any configured-package errors.
3. Run **Two-Phase Capture** silently behind the scenes when a runnable test exists and the target matches the current working tree (never expose `walkthrough begin`, `walkthrough capture`, or `walkthrough abort` as manual steps to the user):
   - **Single Happy-Path Igniter**: Select **1** representative happy-path test case (exact file/line). Prefer **Acceptance Tests** over heavily mocked Unit Tests to capture end-to-end data shapes; only run edge-case tests when explicitly requested by the user.
   - **Begin**: Run `ruby "/absolute/path/to/installed/cw/runtime/bin/comprehension-artifacts" --project PROJECT walkthrough begin` (Ruby 3.3).
     - If `begin` returns `not_git_repo` or `dirty_working_tree`, trigger **Static Fallback** immediately.
     - If `begin` returns `stale_lock_present`, never overwrite the existing lock; verify whether a previous run aborted, run `walkthrough abort` only after confirming it is safe to restore `baseline_sha`, or fall back to **Static Fallback**.
   - **Instrument**: On `begin` success (`baseline_sha` and `trace_path`), insert temporary language-agnostic **Instrumentation** in-place following all **Universal Instrumentation Rules** below. **Strictly sequential**: wait for every instrumentation edit tool call to finish and return before calling `walkthrough capture` — never issue instrumentation edits and `capture` in parallel.
   - **Capture**: In a separate subsequent step, run `comprehension-artifacts --project PROJECT walkthrough capture --cmd "<test_cmd>"` (optional `--timeout <seconds>`, default `30`). The backend executes `<test_cmd>` in a process group, parses/truncates the JSONL trace, unconditionally reverts the working tree via `git reset --hard <baseline_sha>`, verifies the tree is clean, and deletes `trace_path` and the lock file. After `capture` finishes, confirm `git status --porcelain` is empty (in case an open editor buffer flushes stale instrumentation back to disk).
   - **Static Fallback**: If no runnable test exists, the target is a historical commit/diff that differs from the working tree, or `capture` yields no usable trace events, ensure the working tree is clean (calling `walkthrough abort` if a lock remains) and explain statically with a concise top-level **Static Fallback** notice.
4. Reply **directly in chat** (~1–1.5 screens) following [Walkthrough Quality Standard](standard.md): focus on **Structural Signal**, present runtime-grounded explanations cleanly without source badges or test commands, and end with 2–3 specific **Step Into** follow-up targets.
5. Keep persistent repository state **read-only by default** and do **not** write walkthrough Markdown files to disk unless the developer explicitly asks to export or share the walkthrough:
   - **Opt-in export only**: When explicitly requested, save to `.comprehension-workflow/implementation-slices/<slice-id>/walkthroughs/<slug>.md` (active slice) or `.comprehension-workflow/walkthroughs/<slug>.md` (standalone) with a brief `Target`, `Source Commit / Ref`, and `Generated At` header.
   - Persistent source edits, test edits, comments in files, workflow artifact mutations, commits, branch changes, and policy edits require separate authorization. If the developer requests a refinement of an active Workflow slice, return to Workflow's [Refine procedure](../implementation/refine.md).

## Universal Instrumentation Rules

When inserting temporary **Instrumentation** between `walkthrough begin` and `walkthrough capture`:

1. **4-field JSONL to `trace_path` only**: Use the target language's standard library to append one JSON object per line to `trace_path`: `{"file": "path/to/file", "line": 42, "label": "step_name", "data": <json_value>}`.
2. **Preserve return values**: Never break original method return values (for example, preserve implicit returns in Ruby by capturing the value in a local variable before returning it).
3. **Hardcode unmodified `file:line`**: Always hardcode the original `file` path and line number from the unmodified source file; never use runtime line macros such as `__LINE__`.
4. **No `stdout` or side effects**: Never write debug output to `stdout`, and never invoke mutating or lazy-loading methods inside log arguments.
5. **No untracked files in repo**: Never create temporary files inside the repository; write only to the backend-assigned `trace_path` under `/tmp`.
6. **Guard loops**: Avoid unguarded logging inside high-frequency loops (prefer logging before/after loops or capping inner-loop samples).

## Learn from reusable feedback

When the developer says `cw learn` about walkthrough feedback, or offers a reusable preference during a walkthrough, use the shared [Personal Policy Growth procedure](../personal-comprehension-policy.md#grow-a-personal-policy) for `policies/walkthrough.md`. Offer a proposal only when the feedback supports a reusable preference, and apply only after separate, explicit approval of the exact edit.
