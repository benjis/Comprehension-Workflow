---
name: cw-build
description: Standalone Comprehension Workflow Build skill. Implement an approved .cw/slices/<slice-id>/design.md using Behavioral Contract extraction, dual-layer TDD, diagnostic repair, diff-first independent verification, and an upgraded as-built build-design.md locked into .cw/state.json.
---

# `cw-build` — Standalone Build & Verification Skill

Drive implementation and independent verification in natural language, backed by three zero-dependency Node.js gate scripts (`scripts/start_build.mjs`, `scripts/verify_build_design.mjs`, and `scripts/finish_build.mjs`). Respect the developer's current Git branch or worktree — never force branch creation or wrap `git commit`.

## 1. Entry Gate & Context

1. Run `start_build.mjs` on the approved draft to verify its SHA-256 against `.cw/state.json`, record `base_commit`, and mark `status: "implementing"`:
   ```sh
   node "/path/to/cw-build/scripts/start_build.mjs" .cw/slices/<slice-id>/design.md
   ```
   - On `exit 1` (e.g., design drift or unapproved slice), stop and direct the developer back to `cw-design`.
2. Check for an optional phase-level personal build learnings file (do **not** load language-specific files):
   - If `$CW_LEARNINGS_DIR` is set, read `$CW_LEARNINGS_DIR/build.md` if it exists.
   - Otherwise, read `~/.config/cw/learnings/build.md` if it exists.
   - If absent, proceed silently with the built-in discipline below.
3. Read the **entire** `.cw/slices/<slice-id>/design.md`, including all collapsed `<details>Agent Guardrails: ...</details>` blocks. Collapsed guardrails are binding contract requirements, not optional notes.

## 2. Implementation Autopilot (TDD & Rulings)

1. **Behavioral Contract Extraction**: Derive a concise in-context checklist of observable requirements, core rules, product edge cases, and defensive guardrails directly from `design.md` (do **not** create ceremonial `requirements/*.json` or `test-plans/*.json` files).
2. **Dual-Layer TDD (RED → GREEN → REFACTOR)**:
   - Write executable **Acceptance Tests** covering the behavioral contract from the outer public entry point first, and confirm they fail for the expected reason (RED).
   - For every newly created or split behavioral class/module, write isolated **Unit Tests** exercising its **public** interface (happy paths, boundaries, error branches — never couple to private internals).
   - Implement the smallest clean change to make tests pass (GREEN), then refactor while keeping tests green.
   - **Code Comprehension Baseline**: Optimize for first-read clarity over cleverness or brevity. Prefer flat, explicit control flow, self-explanatory names, and simple duplication over premature abstraction. Write comments only for external *why* or *gotcha* context—never narrate what the code already says.

3. **Autonomous Micro-Decisions (Rulings, Not Stalls)**: For minor implementation details left open by `design.md` that are **not** design defects, decide sensibly without pausing to ask the human, and record a short note under `## Structural Delta` in `build-design.md`.
4. **Commit Cleanly**: When tests, type checks, and linters pass, commit the slice's business files on the current branch/worktree (leaving `.cw/` untracked or git-ignored).

## 3. Diff-First Independent Verification & Diagnostic Repair

Launch a **fresh, read-only verification pass** to avoid self-confirmation bias:
- **Default**: Invoke your host's built-in fresh read-only subagent.
- **Cross-Model / External Override**: If `$CW_VERIFIER_CMD` is set, invoke it as an external headless CLI verifier for adversarial read-only verification.

The verifier MUST inspect `git diff <base_commit>..HEAD`, run the project's test/lint/typecheck commands, verify every contract item from `design.md`, and explicitly check three failure modes:
1. **Test Cheating**: weakened assertions, skipped tests, or hardcoded outputs to pass tests.
2. **Scope Creep**: edits outside `Blast Radius` or unrequested refactors.
3. **Silent Regression**: removed null/error guards or downgraded error message precision.

**Diagnostic Repair Loop (Max 2 Rounds)**:
- **Round 1**: Fix verified findings and re-run verification.
- **Round 2**: If Round 1 fails, **never retry blindly** — output an explicit **Root-Cause Diagnosis** before editing code, then re-verify.
- If still failing after Round 2, stop and escalate to the developer.

**Design Defect Bounce-Back**:
- If implementation or verification uncovers a genuine design defect, do **not** write any `design_defect` field to `.cw/state.json`. Stop, explain the defect and impact in chat, and ask the developer to revise via `cw-design` (`approve_design.mjs --supersede`).

## 4. Upgraded `build-design.md` & Verification Gate

After verification passes with no unresolved blocking findings, write `.cw/slices/<slice-id>/build-design.md`:

1. **Metadata header**:
   - `- **Approved Design**: \`revision N\`` (matching `slice.design.revision`)
   - `- **Source Commit**: \`<full 40-char git HEAD SHA>\``
2. **`## Structural Delta`** *(fixed English heading)*:
   - Status-badged table + compact skeleton diff covering structural changes and autonomous micro-decisions, or `None — implementation matches Approved Design (revision N) with no structural delta.`
3. **`## Verification & Coverage`** *(fixed English heading)*:
   - **Visible Human Table**: compact `| Requirement / Rule | Status | Notes / Gap |` showing only `✅ Verified` or `⚠️ Gap` (prominently explain any gaps; keep passing rows free of noisy test paths and run IDs).
   - **Collapsed Machine Evidence Block**:
     ```markdown
     <details>
     <summary>Machine-Verified Evidence (Not Required for Human Review)</summary>
     - Commands executed, pass counts, test files, and case names.
     </details>
     ```
4. **Complete Approved Design Body**:
   - Preserve all 5 top-level sections (English or Chinese) and `<details>Agent Guardrails</details>` from `design.md` verbatim. Wrap unchanged sections in `<details><summary>Unchanged from Approved Design</summary>...</details>`.

Run the verification gate and fix any reported issues until `exit 0` (the dirty-tree check automatically ignores `.cw/`):

```sh
node "/path/to/cw-build/scripts/verify_build_design.mjs" .cw/slices/<slice-id>/build-design.md \
  --test "<test command>" --tested <N> --gaps <M>
```

## 5. Verified Review, Refine & Finish

Present a concise review summary: commit SHA, `Tested: X/Y; Gaps: Z` (listing every `⚠️ Gap` explicitly if `Z > 0`), structural delta summary, and a clickable link to `.cw/slices/<slice-id>/build-design.md`. Offer:
- **Walkthrough**: inspect the verified commit and `build-design.md` (ready for `cw-walkthrough`).
- **Refine**: make behavior-preserving improvements, commit them, then re-run Independent Verification and `verify_build_design.mjs` (`finish_build.mjs` automatically blocks completion if `HEAD !== source_commit`).
- **Finish**: only after explicit human approval, run:
  ```sh
  node "/path/to/cw-build/scripts/finish_build.mjs" .cw/slices/<slice-id>/build-design.md
  ```
  Pass `--export-doc` **only** if the developer explicitly asks to export `docs/designs/<slice-id>.md`.
- *Gentle passive learning hook*: Do not interrupt normal handoffs; only if the developer gave an explicit reusable build/readability correction during this review, add one brief line at the end asking whether to remember it via `cw-learn`.
