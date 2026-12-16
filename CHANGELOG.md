# Changelog

## 0.6.3-dev5

- **Refined `design-draft` presentation & classification rules**:
  - Removed standalone `Concrete Data Trace`; inlined separate `Input:` and `Output:` lines (semantic meaning + concrete example values at entry/transformation/exit boundaries) directly into the Skeleton, and ordered Skeleton before any conditional Mermaid diagram in `Sketch & Data`.
  - Tightened `Product-Decision Edge Cases` with the **Reasonable Disagreement Test**, **No Duplication with `Usage`**, and 4 generic domain-agnostic negative categories routed to collapsed `Agent Guardrails`.
  - Renamed `Trade-offs` to `Assumptions & Trade-offs`, placing the 3-column `Assumptions` table first and `One-Way Door Trade-offs` second, synced `design.md`, `review.md`, and `build-design.md`, and scrubbed remaining language/format leaks from design prompts.

## 0.6.3-dev4

- **Inline `Agent Guardrails` & Mechanical Litmus Tests in Five-Section `design-draft`**: Retained the five existing design sections (`Goal & Scope`, `Usage`, `Sketch & Data`, `Rules & Edge Cases`, `Trade-offs`) while folding agent-only constraints (`Out of Scope / Non-Goals`, `Detailed Schemas, Templates & File Layouts`, `Technical-Defensive Edge Cases & Test Checklist`, `Reversible / Local Implementation Choices`) into inline `<details>` blocks inside each section.
- **Explicit `Input -> Output` Skeleton, Concrete Data Trace & Core Invariants**: Embedded four domain-agnostic mechanical classification rules into `design/standard.md` and `templates/design-draft.md` (Edge Case observability test, 4-item One-Way Door trade-off whitelist + Anti-Completion-Bias escape hatches, 1-line Pre-Assumption surfacing format, and explicit `Input -> Output` skeleton + mandatory real-value Concrete Data Trace), and aligned `design.md`, `review.md`, `requirements.md`, `verification.md`, `build-design.md`, and `artifact-contract.md` so collapsed `Agent Guardrails` remain binding for implementation and verification.

## 0.6.3-dev3

- **Domain-organized `lib/` & pruned examples**: Reorganized `lib/comprehension_workflow/` by domain (`design/`, `implementation/`, `policy/`), merged `artifact_error.rb` + `unique_json_object.rb` into `record_fields.rb` and `design/approve.rb` + `design/feedback.rb` into `design/decision.rb`, and removed the redundant `examples/personal-comprehension-policy/` starter directory.
- **Upgraded `cw learn` experience**: Persisted pending proposals in `<policy_dir>/.pending/<sha256>.json` so `apply <SHA256>` needs only the digest, added exact `diff -u` output and rule-level `add` (`"rule"`) append mode to `propose` (plus `--init` for unconfigured directories), and preloaded `existing_policies` in `interact learn`.
- **Documentation**: Updated `README.md` and `README.zh-CN.md` for layered personal policies, upgraded `cw learn`, `build-design.md` delta/coverage presentation, and chat-first debugger walkthroughs.

## 0.6.3-dev2

- **Personal Policy layered discovery & visibility**: Replaced flat-only discovery with deterministic, `realpath`-deduplicated layered discovery (`policies/<phase>.md`, `policies/<phase>/*.md`, `policies/<lang>.md`, `policies/<lang>[-_]*.md`, `policies/implementation/<lang>/*.md`), added `ignored_files` reporting in `cw policy`, enabled subdirectory `propose`/`apply`, and exposed `loaded_policies` in phase-entry CLI outputs (`interact`, `create`, `approve`, `write`).
- **`build-design.md` mental-model delta & Verification coverage matrix**: Upgraded `## Structural Delta` with GFM status badges (`🟢 As Designed`, `🔵 Added`, `🟡 Modified`, `🔴 Removed`) and a ```` ```diff ```` skeleton comparison, folded verbatim unchanged sections inside `<details>`, added a 1:1 `## Verification & Coverage` matrix (`✅ Tested` / `⚠️ Not Tested`), and surfaced coverage counts and `⚠️ Not Tested` gap reasons in Verified Implementation Review.
- **Debugger-Style Walkthrough (Chat-First)**: Upgraded walkthroughs to render directly in chat (~1–1.5 screens) with 3–5 high-value breakpoints, a State-Delta table, 15–30 line excerpts with inline comments directly above key lines, a collapsible `<details>` edge path, opt-in file export only, and 2–3 interactive **Step Into** follow-ups.
- **Design Phase pruning**: Extracted shared `Design::Decision` persistence across `Approve` and `Feedback`, removed the unused `overall_feedback` input alias, and pruned legacy v0.2/v0.5 migration fossils and duplicate wording across `standard.md`, `design.md`, and `design-draft.md`.

## 0.6.3-dev1

- **Design Phase presentation & cognitive-load refinement**: Updated the Design Standard, draft template, authoring/review/as-built guides, and starter personal policy with a **Mental Model → Markdown Presentation** mapping table, conditional/purpose-fit Mermaid diagram rules (forbidding redundant linear flowcharts), compact `Rules & Edge Cases` contract tables, `Trade-offs` decision tables that explicitly surface implicit behavioral decisions (with `> [!IMPORTANT]` callouts when critical), and `<details>` progressive disclosure.
- **Agent round-trip & latency optimizations (Quick Wins)**: Inlined the `interact` CLI invocation in `cw.md` (`SKILL.md`), auto-included `diff` in `draft` stdout for `v2+`, preloaded `walkthrough` personal policy in `interact walkthrough`, removed redundant `resume` CLI calls after `interact resume`/`design`, and added runtime-resolved `next_guides` paths to `interact`, `create`, `approve`, and `write` outputs.

## 0.6.2

- **DeepSeek Harness (DSH) minimal plugin wrapper**: Added `package.json` (`dsh-comprehension-workflow`), `cordis.patch.yml`, and `lib/index.js` so Comprehension Workflow can be loaded as a DSH plugin, mounting `skills/cw` (symlink with copy fallback) with lifecycle cleanup and a non-blocking Ruby 3.3+ startup check. No breaking changes to the core workflow.

## 0.6.1

- **Design & Build Design `Sketch & Data` enhancements**: Required minimal external input/configuration example schemas when slices involve YAML/JSON config or external API input, and required concise one-line responsibility comments on every public and core collaboration method in both initial Design Drafts and `build-design.md` skeletons.
- **Build Design (`build-design.md`) standalone as-built design & `status` hints**: Upgraded `build-design.md` from a delta-only snapshot to a complete, standalone as-built design merged from the full `Approved Design` (`versions/vN/vN.md`) plus the `Structural Delta`, updated `Sketch & Data` (Mermaid collaboration diagram, public/core skeleton, and source/test file layout), and verbatim unchanged sections (`Goal & Scope`, `Usage`, `Rules & Edge Cases`, `Trade-offs`). Added optional `structural_decisions` on `implementation/<n>.json`, on-demand `build-design.md` generation after `conformant` Independent Verification (updated or removed on `refine` if structural delta is eliminated), and real-time `build_design` status hints (`pending`, `stale`, `current`) in `comprehension-artifacts status` and `interact status` during Verified Developer Review without blocking `finish`.
- **Mandatory Acceptance / Unit Test layering**: Enforced clear separation between Acceptance Tests (`spec/acceptance/`) and Unit Tests (`spec/unit/`), required public-interface-only Unit Tests for every newly created or split behavioral class/module (excluding pure methodless `Data.define`/`Struct` value objects), and required Independent Verification to report missing Unit Tests as findings.
- **`cw version` command**: Added `version` to `cw` / `cw-dev` interactive commands and allowed pre-release suffixes (such as `0.6.1-dev`) in `VERSION`.
- **Documentation**: Restored dedicated `Installation` sections in `README.md` and `README.zh-CN.md`.

## 0.6.0

- **Branch isolation in the current checkout**: `prepare-source [BASE_BRANCH]` now creates or switches to `feat/implementation/<slice-id>` directly in the active repository or worktree instead of forcing a new external worktree, while requiring a clean working tree (ignoring untracked `.agents/` and `.comprehension-workflow/` directories) and preserving discovery of existing worktrees.
- **Streamlined Design, Implementation, and Verification**: Replaced the legacy web review server with five-section Markdown Design Drafts, added atomic `commit-source` test-and-commit locking, and removed `file_manifest` / `implementation-discoveries` in favor of `git_commit` source verification.
- **Debugger-style Walkthroughs with persistence**: Added target-granularity depth control, Mermaid syntax safety rules (`snake_case` prefixed IDs and double-quoted labels), and default persistence to `.comprehension-workflow/.../walkthroughs/<slug>.md` with concise chat summaries and file links.

## 0.5.1

- Install the `cw` Skill for the full workflow, refinement, and on-demand walkthroughs. Invoking it without a subcommand shows checked status.
- Set up and inspect optional Personal Policy with `cw init` and `cw policy`. Use `cw learn` to propose a reusable preference for approval.

## 0.5.0

### Personal preferences

- Keep Design, Implementation, and Walkthrough preferences in a Markdown directory you own. Set `CW_PERSONAL_POLICY_DIR` to use it across projects or worktrees. The workflow can propose updates based on feedback, and you decide which changes to save.

### Walkthroughs and verified changes

- Install **Comprehension Walkthrough** as a standalone Skill. Ask it to explain a file, method, selection, commit, diff, or Workflow slice using the actual source.
- After independent verification, choose **Review / Explain**, **Refine**, or **Finish**. Review / Explain uses the Walkthrough Skill. A refinement that preserves the approved behavior uses the existing tests and gets fresh independent verification.

### Design and implementation

- Use the updated Design Standard and template to show who owns each important operation, its inputs and results, its effects, and the trade-offs behind significant choices.
- Use **RED → GREEN → REFACTOR** for genuinely new executable behavior at both the acceptance and unit test levels. Reuse prepared acceptance tests, record existing passing tests as a baseline, and explain when additional unit tests are unnecessary. Independent verification checks the applicable suites against the same source version.

## 0.4.1

- Add multiple inline annotations to a single Design Review target. Each comment keeps its own category and can be edited or removed individually before submission.
- Use the updated Design Standard to choose the simplest design that covers the full slice. Check whether existing components can meet the need, and preserve required guarantees and important failure paths when simplifying.

## 0.4.0

### Design and review

- Use the new Structured Behavioral Pseudocode specification to describe expected behavior, important decisions, and failure paths in readable, indented steps.
- Add inline annotations to concepts, responsibilities, data structures, data flows, rationales, and pseudocode blocks. Use the **Simplify / Remove** and **Split / Decompose** categories to flag where the design needs less complexity or clearer boundaries.
- **Approve Design** approves the exact draft on screen. **Submit Feedback** records clarifications or localized changes for the next minor draft revision, such as `v1.0 → v1.1`. **Reject with Reason** sends the design back for a major revision, such as `v1.1 → v2.0`. Each revised draft requires explicit approval. New clarification requests use **Submit Feedback**. Previously saved clarification records can still be resumed.

### Implementation and verification

- Use a red, green, refactor cycle for suitable implementation and repair work. Run the relevant acceptance tests against the final candidate and retain test evidence.
- When Git is usable, work on an isolated `feat/implementation/<slice-id>` branch. The Commit Gate runs required tests and commits only selected changes, or reuses a matching commit. Independent verification uses the full commit SHA. A file manifest and snapshot remain available when Git is unsuitable.

### Completion

- Export the Completion Walkthrough to Markdown with `completion-markdown` after Technical Completion. Read verified source excerpts, explanations, evidence, and known gaps offline.

## 0.3.1

- Install the self-contained Comprehension Workflow Skill directly with `npx skills add benjis/Comprehension-Workflow`. The package includes the Ruby Controller, templates, policies, and both review pages.
- Use project-level or global installation with Skills CLI. Link and copy modes are covered by installation tests. Individual agents' full workflow compatibility has yet to be verified.
- If you installed 0.3.0 with `bin/release`, follow the README migration steps before installing into the same scope.
- Maintainers can prepare and publish releases with `bin/manage-release`. The release guide covers validation, manual publication, and recovery.

## 0.3.0

- Open the interactive Completion Review by default after Technical Completion. The static walkthrough remains available for offline reading.
- Track Human Comprehension sign-off separately from Functional Conformance and Comprehension Delivery. Resume from saved sign-off, pending feedback, or clarification even if the original command output was lost.
- Save clarification answers and reopen the same review. Browser confirmations explain how to resume if the Agent's turn ended.
- Accept feedback on valid walkthroughs with explicit explanation gaps. Preserve technical Completion for historical slices without a usable walkthrough.

## 0.2.1

- Design Review waits for the human decision whenever the Agent's runner supports it. If the turn must end, the Agent checks the saved state and tells the human to say **Resume Comprehension Workflow**.
- Browser confirmations identify what was saved after approval, rejection, or a clarification question. They explain how to resume if the Agent has stopped.
- `status` and `resume` now list unanswered clarification records while a decision is pending. If the original command output was lost, the Agent can continue from the saved decision or reopen the pending review using the same Design and Focus Basis.
- Added regression coverage for lost command output, interrupted reviews, the approval guard, and release packaging.
