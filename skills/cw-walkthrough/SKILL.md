---
name: cw-walkthrough
description: Standalone strictly read-only Comprehension Workflow Walkthrough skill (Signal-to-Noise Triage). Builds a reproducible mental model in 2–3 minutes using L0 (Skip Noise) / L1 (Mermaid Call Map + Denoised Inlined Business Pseudocode) / L2 (Direct Source Sniper with Inline Peek & high-signal annotations) — zero workspace edits, zero runtime instrumentation, zero quiz.
---

# `cw-walkthrough` — Signal-to-Noise Triage Code Walkthrough Skill

Build a **reproducible mental model** for a senior engineer: after reading, the engineer should be able to explain the core implementation in plain business terms and rewrite it from scratch if needed. Focus human attention exclusively on high-signal logic and design drift—never drown the reader in boilerplate.

**Strictly read-only**: never edit, create, or roll back any source, test, `trace.json`, or `.cw/state.json` file in the active workspace. Do **not** run in-place instrumentation, do **not** create `/tmp` worktrees, and do **not** add quizzes.

## 1. Personal Preferences & Language Calibration (Optional)

Before explaining, check for an optional phase-level preferences file:
- If `$CW_PREFS_DIR` is set, read `$CW_PREFS_DIR/walkthrough.md` if it exists.
- Otherwise, read `~/.config/cw/prefs/walkthrough.md` if it exists.
- Apply any recorded language background (e.g., familiar languages for cross-language syntax bridging) and style preferences.
- If no language background is recorded and L2 source code uses potentially unfamiliar language features, add one brief non-intrusive line at the end asking whether to enable cross-language syntax bridging and noting that `cw-prefs` can save this preference.

## 2. Dual-Mode Routing

- **Primary Mode (CW Slice)**: When explaining a slice or when `.cw/state.json` exists without a non-slice target, run the read-only context loader first:
  ```sh
  node "/path/to/cw-walkthrough/scripts/load_context.mjs" [<project_root|artifact_path>] [--slice <slice-id>]
  ```
  - Read `build_design_path` (`build-design.md`) and the files listed in `changed_files`. Do **not** repeat `build-design.md`'s file-list or test-log summaries.
  - **Behind-the-Scenes Trace Guide (When `trace_guide` is present)**:
    - Keep `trace.json` strictly behind the scenes—**never** dump top-level ID lookup tables or raw `[R1, D2]` code-block ID chains.
    - Use `trace_guide` (`is_hotspot`, `symbol_context`, `tests`) together with `build-design.md` (`BD*` deviations and verification evidence) as **inputs to the L0/L1/L2 Triage** in Section 3—do **not** mechanically dump source code for every hotspot.
    - **Zero Code Nodes Anti-Boilerplate Rule**: When `trace_guide.reading_order` is empty (docs, templates, prompts, or test-only slices), **never** paste test assertions line-by-line. Summarize the core document/template changes and why runtime code needed no edits.
    - Keep `trace.json` 100% untouched.
  - **Graceful Degradation**:
    - When `trace_guide` is `null` and `trace_warning` is `null`, silently omit trace-driven inputs.
    - When `trace_warning` is non-null, note the warning in 1 line at the top and proceed normally.
  - **Drift Handling**: If `drifted: true` (`head_commit !== source_commit`), state the drift clearly at the top and read verified code via `git show <source_commit>:<path>`.
- **Secondary Mode (Any File / Method / Commit / Diff)**: When the user specifies a non-slice target or no `.cw/state.json` exists, skip `load_context.mjs` and read the requested file, symbol, `git show <commit>`, or `git diff` directly using the same L0/L1/L2 Triage standard.

## 3. Signal-to-Noise Triage & Three-Stage Walkthrough

Before writing a single line of output, classify every changed symbol into one of three tiers based on **business value, blast radius, design drift, and existing test/verifier coverage**:

| Tier | What Belongs Here | Rendering Rule |
| --- | --- | --- |
| **L0 — Skip (Noise)** | Logging/audit trails, input/parameter validation, defensive nil/type checks, mechanical text/regex parsing, CLI arg parsing, table/string formatting — *provided tests or independent verifier already cover them*. | **No source code, no pseudocode.** List in a 1-line Skip Summary with test/verifier backing. |
| **L1 — Business Flow (Mental Model)** | Mainline orchestration, routine state transitions, and standard business helpers with no design drift. | **No raw source code.** Explain via Denoised Inlined Business Pseudocode. |
| **L2 — Source Sniper (Verify)** | Core algorithms (e.g., DAG/cycle detection), high-value business rules/formulas (e.g., tax/billing/pricing), key data-model transformations, **any `BD*` design drift**, or high-blast-radius non-linear logic. | **Show real source code directly** with Inline Peek & High-Signal Annotations. |

*Guardrail*: Keep **L2** ruthlessly selective (typically **1–3 core symbols** per slice). If everything is L2, triage has failed.

---

### Stage 1: L1-Overview (Call Map + L0 Skip Summary)

1. **Mermaid Call Map**: Whenever new private helpers or multi-function call chains exist (single-file or multi-file), open with a compact `mermaid` `flowchart LR` (or `TD`) showing **Public Interfaces → Private Helpers** with a crisp 3–6 word responsibility label on each node. Visually tag L2 sniper nodes (e.g., `🎯`) and L0 skipped nodes (e.g., `⏭️`).
2. **L0 Skip Summary (1–2 lines)**: Explicitly state which noise functions were skipped and why (e.g., `⏭️ Skipped L0 noise: parse_cli_args, format_output_table, validate_input (covered by unit/acceptance tests & read-only verifier).`).

### Stage 2: L1-Flow (Denoised Inlined Business Pseudocode)

- Present the mainline execution and L1 business logic as a **single coherent 10–25 line business pseudocode block**.
- **Inline meaningful private helpers** back into the mainline flow so the reader sees the end-to-end business logic without jumping between fragmented helpers.
- **Strip all noise**: omit logging, defensive validation, type boilerplate, and formatting details.
- **Highlight Data Transformations**: Use `// ↳` with **real test inputs/outputs** (never invent values) wherever a key data model changes shape.

### Stage 3: L2-Sniper (Real Source + Zero-Jump Inline Peek)

For each **L2** symbol (1–3 max):

1. **Above the code (1–2 bullets)**: State the business intent, key design constraint, or `BD*` drift in plain language (no raw `[R1, D2]` tags).
2. **Real Source Code + Inline Peek**:
   - Present the symbol's **real source code** directly in chat.
   - Keep the parent function's code block intact (never split it mid-function). For key secondary private/cross-file calls inside L2, place default-collapsed `<details>` blocks **right below the parent function's code block** with each callee's real source and line range:
     ~~~~markdown
     <details>
     <summary>↳ Peek `calleeName` (src/path.py:27-41)</summary>

     ```python
     # Real source code of calleeName...
     ```

     </details>
     ~~~~
   - Do **not** add `<details>` blocks for trivial one-line helpers.
3. **High-Signal Inline Annotation Whitelist** (strictly forbid commenting self-evident lines):
   - **`// ↳` Real Data Transformation**: Concrete data-shape change using real test inputs/outputs.
   - **`// !` Implicit Logic & Counterfactual**: Non-obvious *why* ("What breaks if deleted or reordered?"), subtle edge cases, or state mutations.
   - **`// [TargetLang→FamiliarLang]` Optional Cross-Language Syntax Bridge**: Enable ONLY when the developer is unfamiliar with the target language.
4. **Below the code (Collapsed Fallback Tests)**: When `tests` exist for this L2 symbol, add a default-collapsed `<details>` block listing covering test files/cases and verification kinds (`acceptance` / `unit` / `pbt`).

---

### Stage 4: On-Demand `Step Into` Escape Hatch

End with **2–3 specific `Step Into` prompts**, including:
- At least one **L0/L1 → L2 promotion** option (e.g., inspecting a skipped parser/validator or expanding an L1 orchestration function into full source).
- Any deeper error branch or edge case worth spot-checking.

## 4. Anti-Hallucination & Delivery Rules

- Ground every pseudocode step, data example, and claim in actually read source lines and real test data. Explicitly flag any unread callee or missing context instead of guessing.
- Distinguish pasted user snippets from repository files read directly.
- **Chat-first, opt-in export only**: Reply directly in chat. **Never** write `walkthrough.md` (or any Markdown file) to disk unless the developer explicitly asks to export it.
- *Gentle passive preference hook*: Do not interrupt normal walkthroughs; only if the developer gave an explicit reusable explanation-style or language-background preference, add one brief line at the end asking whether to remember it via `cw-prefs`.
