---
name: cw-walkthrough
description: Standalone strictly read-only Comprehension Workflow Walkthrough skill. Explain verified CW slices or any file, method, commit, or diff using Code-First Zero-Jump Inline Peek (<details>) and high-signal inline annotations (// ↳, // !, optional cross-language syntax bridging) — zero workspace edits, zero runtime instrumentation, zero quiz.
---

# `cw-walkthrough` — Standalone Read-Only Code Walkthrough Skill

Explain real code like a senior engineer reading a live call stack. **Strictly read-only**: never edit, create, or roll back any source, test, `trace.json`, or `.cw/state.json` file in the active workspace. Do **not** run in-place instrumentation, do **not** create `/tmp` worktrees, and do **not** add quizzes.

## 1. Personal Preferences & Language Calibration (Optional)

Before explaining, check for an optional phase-level preferences file:
- If `$CW_PREFS_DIR` is set, read `$CW_PREFS_DIR/walkthrough.md` if it exists.
- Otherwise, read `~/.config/cw/prefs/walkthrough.md` if it exists.
- Apply any recorded language background (e.g., familiar languages for cross-language syntax bridging) and style preferences.
- If no language background is recorded and the target code uses potentially unfamiliar language features, add one brief non-intrusive line (before or at the end) asking whether to enable cross-language syntax bridging and noting that `cw-prefs` can save this preference.

## 2. Dual-Mode Routing

- **Primary Mode (CW Slice)**: When explaining a slice or when `.cw/state.json` exists without a non-slice target, run the read-only context loader first:
  ```sh
  node "/path/to/cw-walkthrough/scripts/load_context.mjs" [<project_root|artifact_path>] [--slice <slice-id>]
  ```
  - Read `build_design_path` (`build-design.md`) and the files listed in `changed_files`. Do **not** repeat `build-design.md`'s deviation or file-list summaries—jump straight into the real code.
  - **Behind-the-Scenes Trace Guide (When `trace_guide` is present)**:
    - Keep `trace.json` strictly behind the scenes—**never** dump top-level relationship diagrams, ID lookup tables, or raw `[R1, D2]` code-block ID chains.
    - When `trace_guide.reading_order` is non-empty, use it to orchestrate a **code-driven walkthrough**:
      1. **Short Reading Route**: Open with 1–2 sentences naming the core changed files and highlighting any `is_hotspot: true` functions to inspect first.
      2. **Three-Layer Code Segment Rhythm**: Walk through core functions following `reading_order` and natural execution order. For each segment with an entry in `trace_guide.symbol_context`:
         - **Above the code (Plain-Language Intent)**: Distill 1–2 crisp bullets stating the business goal (`requirements`) and key design constraints (`designs`, noting edge cases or `build-delta` adjustments naturally) in plain human language—no raw ID tags.
         - **Middle (Code-First Inline Peek)**: Present real source code using the Inline Peek and annotation standards below.
         - **Below the code (Collapsed Fallback Tests)**: When `tests` is non-empty, add a default-collapsed `<details>` block listing the covering test files/anchors and verification kinds (`acceptance` / `unit` / `pbt`) so tests stay accessible without cluttering the main code flow.
    - **Zero Code Nodes Anti-Boilerplate Rule**: When `trace_guide.reading_order` is empty (docs, templates, prompts, or test-only slices with zero code nodes), **never** paste `expect(...).toContain(...)` test assertions line-by-line as a mechanical log. Focus on the core document/template changes and, when applicable, the key mechanism explaining why existing runtime code needed no edits.
    - Keep `trace.json` 100% untouched (strictly read-only; never validate, repair, or rewrite `trace.json` here).
  - **Graceful Degradation (No `trace.json` or `trace_warning`)**:
    - When `trace_guide` is `null` and `trace_warning` is `null` (no `trace.json`), silently omit all trace-driven routing and context—never print an empty placeholder.
    - When `trace_warning` is non-null (malformed `trace.json` or unsupported `schemaVersion`), note the warning in 1 line at the top and proceed normally with the code walkthrough.
  - **Drift Handling**: If `drifted: true` (`head_commit !== source_commit`), state the drift clearly at the top of your reply and read the verified code via `git show <source_commit>:<path>` rather than assuming the working tree matches the verified slice.
- **Secondary Mode (Any File / Method / Commit / Diff)**: When the user specifies a non-slice target or the project has no `.cw/state.json`, skip `load_context.mjs` and read the requested file, symbol, `git show <commit>`, or `git diff` directly using the same Code-First Inline Peek standard.

## 3. Code-First Inline Peek Standard

Never hide real code behind a plain-prose summary, and never rewrite real code into pseudocode.

### Cross-File Navigation Map (Multi-File Only)

- **Single-file slice**: Skip any call-tree map and start directly with the real entry-point code.
- **Multi-file slice (≥ 2 files)**: Place a compact 3–5 line indented call chain at the top as a navigation map:
  ```text
  entryFn(input)                    [src/entry.mts:12]
    ├─ validate(input)              [src/validate.mts:8]
    └─ persist(payload)             [src/store.mts:34]
  ```

### Mainline Source + Zero-Jump Inline Peek

- Present the core entry method's **real source code** directly in chat. Never reorganize or split source execution order by requirement, and never attach raw `[R1, D2]` ID lists to headings or code blocks.
- At key private or cross-file function calls, split the code block right below the call line and insert a default-collapsed `<details>` block showing the callee's real source code and line range:
  ~~~~markdown
  <details>
  <summary>↳ Peek `calleeName` (src/path.mts:27-31)</summary>

  ```ts
  // Real source code of calleeName...
  ```

  </details>
  ~~~~
- **Skip trivial helpers**: Do **not** expand or add `<details>` blocks for obvious one-line helpers (e.g., simple formatting or string concatenation) to avoid visual noise.

### High-Signal Inline Annotation Whitelist (No Obvious Narration)

Strictly forbid commenting self-evident lines (e.g., `const unusedDays = totalDays - usedDays` must have **zero** comments). Insert inline comments ONLY for these three categories:

1. **`// ↳` Real Data Transformation**: Show concrete data-shape changes using real test inputs/outputs (never invent values):
   ```ts
   const resolved = resolveTarget(targetPath);
   // ↳ "/repo/.cw/slices/rate-limiter/build-design.md" → { projectRoot: "/repo", inferredSliceId: "rate-limiter" }
   ```
2. **`// !` Implicit Logic & Counterfactual**: Explain non-obvious *why* ("Why must this be written this way? What breaks if this line is deleted or reordered?") and highlight state mutations or side effects.
3. **`// [TargetLang→FamiliarLang]` Optional Cross-Language Syntax Bridge**: Enable ONLY when the developer is unfamiliar with the target language; briefly analogize unfamiliar syntax sugar to their familiar language.

### On-Demand `Step Into` Follow-Ups

End with **2–3 specific `Step Into` entry points** (deeper callees, error branches, or edge cases) so the developer can expand further on demand.

## 4. Anti-Hallucination & Delivery Rules

- Ground every claim in actually read source lines and real test data. Explicitly flag any unread callee or missing context instead of guessing.
- Distinguish pasted user snippets from repository files read directly.
- **Chat-first, opt-in export only**: Reply directly in chat. **Never** write `walkthrough.md` (or any Markdown file) to disk unless the developer explicitly asks to export it.
- *Gentle passive preference hook*: Do not interrupt normal walkthroughs; only if the developer gave an explicit reusable explanation-style or language-background preference, add one brief line at the end asking whether to remember it via `cw-prefs`.
