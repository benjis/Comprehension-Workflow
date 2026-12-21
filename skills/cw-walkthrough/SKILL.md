---
name: cw-walkthrough
description: Standalone strictly read-only Comprehension Workflow Walkthrough skill. Explain verified CW slices or any file, method, commit, or diff using L1 Execution Spine and L2 // ↳ inline data-transformation annotations — zero workspace edits, zero runtime instrumentation, zero quiz.
---

# `cw-walkthrough` — Standalone Read-Only Code Walkthrough Skill

Explain real code like a senior engineer reading a live call stack. **Strictly read-only**: never edit, create, or roll back any source, test, or `.cw/state.json` file in the active workspace. Do **not** run in-place instrumentation, do **not** create `/tmp` worktrees, and do **not** add quizzes.

## 1. Personal Learnings (Optional)

Before explaining, check for an optional phase-level learnings file:
- If `$CW_LEARNINGS_DIR` is set, read `$CW_LEARNINGS_DIR/walkthrough.md` if it exists.
- Otherwise, read `~/.config/cw/learnings/walkthrough.md` if it exists.
- If missing, proceed silently with the L1 + L2 standard below.

## 2. Dual-Mode Routing

- **Primary Mode (CW Slice)**: When explaining a slice or when `.cw/state.json` exists without a non-slice target, run the read-only context loader first:
  ```sh
  node "/path/to/cw-walkthrough/scripts/load_context.mjs" [<project_root|artifact_path>] [--slice <slice-id>]
  ```
  - Read `build_design_path` (`build-design.md`) and the files listed in `changed_files`.
  - **Drift Handling**: If `drifted: true` (`head_commit !== source_commit`), state the drift clearly at the top of your reply and read the verified code via `git show <source_commit>:<path>` rather than assuming the working tree matches the verified slice.
- **Secondary Mode (Any File / Method / Commit / Diff)**: When the user specifies a non-slice target or the project has no `.cw/state.json`, skip `load_context.mjs` and read the requested file, symbol, `git show <commit>`, or `git diff` directly using the same L1 + L2 standard.

## 3. L1 + L2 Walkthrough Standard

### L1 (Default Chat Output — ~1 to 1.5 Screens)

1. **Cross-File Execution Spine**: Show an indented call tree with data-flow annotations linking *"problem → design choice → cross-file module collaboration"* (prefer an indented tree over flat tables for multi-module flows):
   ```text
   entryFn(input)                    [src/entry.mts:12]
     ├─ validate(input)              [src/validate.mts:8]  → normalized payload or throw
     └─ persist(payload)             [src/store.mts:34]    → atomic write & return summary
   ```
2. **Unexpected Changes & Micro-Decision Lens**: Explicitly call out `Structural Delta`, autonomous rulings (`Rulings`), and any `changed_files` outside the design's `Blast Radius` (or note "None" when clean).
3. **Step Into Follow-Ups**: End with **2–3 specific `Step Into` targets** (callee function, error branch, or edge case) the developer can ask to expand next.

### L2 (On-Demand Drill-Down)

When the developer asks to `Step Into` a target (or requests deep detail):
1. Quote the **real source code** (never paraphrased pseudocode) with clickable file/line links.
2. Add debugger-style inline `// ↳` comments showing concrete data-shape transformations (use real test fixture inputs/outputs when available; never invent values):
   ```ts
   const resolved = resolveTarget(targetPath);
   // ↳ "/repo/.cw/slices/rate-limiter/build-design.md" → { projectRoot: "/repo", inferredSliceId: "rate-limiter" }
   ```
3. Include **counterfactual notes** for key defensive/boundary lines (*"What breaks if this line is deleted?"*).

## 4. Anti-Hallucination & Delivery Rules

- Ground every claim in actually read source lines and real test data. Explicitly flag any unread callee or missing context instead of guessing.
- Distinguish pasted user snippets from repository files read directly.
- **Chat-first, opt-in export only**: Reply directly in chat. **Never** write `walkthrough.md` (or any Markdown file) to disk unless the developer explicitly asks to export it.
- *Gentle passive learning hook*: Do not interrupt normal walkthroughs; only if the developer gave an explicit reusable explanation-style preference, add one brief line at the end asking whether to remember it via `cw-learn`.
