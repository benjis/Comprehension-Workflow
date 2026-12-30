# Comprehension Workflow (CW)

**English** · [简体中文](README.zh-CN.md)

**An AI coding workflow built for engineers, with human comprehension as the #1 rule.**

AI coding agents can generate thousands of lines of code in minutes—yet leave you spending hours figuring out what they actually changed, why they changed it, what silent assumptions they made, whether the tests actually prove anything, and how the generated code even works. **Human comprehension does not scale at the speed of AI code generation.**

Comprehension belongs throughout the entire development lifecycle, not as an afterthought once the code is written. **Comprehension Workflow (CW)** centers on a tight **Design → Build → Walkthrough** inner loop (`cw-design`, `cw-build`, `cw-walkthrough`) plus phase-scoped personal preferences (`cw-prefs`)—zero runtime dependencies, without forcing ticket trackers or heavy planning frameworks on you. Two **optional** upstream planning skills (`cw-discover`, `cw-slices`) are also bundled if you want comprehension-first requirement discovery and vertical slicing before entering `cw-design`.

> *This README practices what CW preaches: high-signal information you care about stays visible, while secondary details fold away on demand.*

**Prerequisites:** Git and **Node.js 18+** (zero runtime dependencies).

---

## How It Works

```mermaid
flowchart LR
    discover["cw-discover (Optional)<br/>Requirement Discovery &<br/>Behavioral Spec"] -.-> slices["cw-slices (Optional)<br/>Vertical Comprehension<br/>Slicing"]
    slices -.-> design["cw-design<br/>Clear Design &<br/>Key Trade-offs"]
    design --> build["cw-build<br/>Hands-Off TDD &<br/>Independent Review"]
    build --> walkthrough["cw-walkthrough<br/>Signal-to-Noise Triage<br/>Walkthrough"]
    design -.-> prefs["cw-prefs<br/>Personal Engineering<br/>Preferences"]
    build -.-> prefs
    walkthrough -.-> prefs
```

| Skill | Core Focus | How It Works |
| --- | --- | --- |
| **`cw-discover`** *(Optional)* | **Behavior-only requirement discovery** | *Separate what you are building and why from premature implementation details.*<br>• Runs comprehension-first batch grilling (or sanitizes existing PRDs/specs) into a thin, behavior-only spec (`.cw/specs/<spec-name>.md`) plus shared domain vocabulary (`.cw/terminology.md`).<br>• Defers CLI flags, schemas, and internal modules to `cw-design`. |
| **`cw-slices`** *(Optional)* | **Comprehension-sized vertical slicing** | *Size slices by human comprehension and risk isolation, not arbitrary story counts.*<br>• Breaks a behavioral spec into vertical `.cw/slices/<slice-id>/slice.md` units with minimal `Blocked by` edges, 100% User Story mapping, and `High` / `Low` Risk Hints.<br>• Feeds directly into `cw-design` (or skips straight to `cw-design` for single-slice work). |
| **`cw-design`** | **Separate human decisions from machine details** | *Developers should understand the design decisions and trade-offs behind the code they own.*<br>• Traditional AI specs mix human trade-offs with agent instructions into one wall of text. `cw-design` splits them apart.<br>• Pushes back on oversized slices, lays out human-facing decisions in causal order (`Goal & Scope` → `Usage` → `Business Rules` → `Assumptions & Trade-offs` → `Architecture & Data`, including `Blast Radius` and cleanup scope), and folds mechanical guardrails out of sight.<br>• Automatically runs a **single-shot, clean-context Adversarial Design Review** (max 5 `🔴 Blocker` / `🟡 Tradeoff` findings) and presents a Triage Table alongside `design.md`, followed by a 3-action gate (`Approve` / `Explain` / `Revise`). |
| **`cw-build`** | **Hands-off TDD, Blast Radius gate & independent review** | *AI-generated code should be understandable by design, rather than relying on post-hoc explanations to mask complexity.*<br>• Runs dual-layer TDD, stops on business gaps instead of guessing, and enforces a deterministic Blast Radius gate right after committing.<br>• A fresh, read-only subagent—or another model of your choice for **cross-model adversarial review**—audits `git diff` for contract breaks, test cheating, and scope creep (letting the same agent grade its own homework just produces excuses).<br>• Outputs an as-built blueprint (`build-design.md`) focused on **completeness**, so you can verify at a glance that every approved requirement was actually tested. |
| **`cw-walkthrough`** | **Signal-to-noise triage walkthrough** | *Code walkthroughs should build a reproducible mental model in 2–3 minutes—never drown you in boilerplate.*<br>• Triages changed symbols into **L0 Skip (Noise)**, **L1 Business Flow** (Mermaid Call Map + denoised inlined pseudocode), and **L2 Source Sniper** (real source code with collapsed `<details>` peeks and high-signal annotations).<br>• Strictly read-only on your workspace. |
| **`cw-prefs`** | **Phase-scoped personal preferences** | *Everyone understands code differently. AI-assisted development should adapt to the developer, not the other way around.*<br>• Captures your engineering taste and review habits by phase (`design`, `build`, `walkthrough`).<br>• Unlike static, ever-growing global rules files, preferences stay isolated by phase, auto-prune duplicates, and always show a diff for your explicit approval before saving. |
| **`dumb-it-down`** *(On-Demand)* | **Plain-language design translator** | *Rephrase any technical doc for comprehension without dropping critical rules or implementation complexity.*<br>• Works standalone on any RFC, architecture doc, or spec—and powers the read-only `Explain` option at the `cw-design` approval gate.<br>• Strictly read-only: translates jargon into concrete behavior, spotlights the trickiest 1–2 traps, and ends with a sign-off checklist. |

---

## Built for Small Slices (Not Long-Running Autonomous Agents)

Long-running autonomous agents may have a place in open-ended research or throwaway prototypes. For enterprise business logic, however, they quietly accumulate silent drift until code review and auditing spin out of control. Even the AI labs selling long-running autonomous agents don't rely on them internally to ship giant PRs—their own engineers merge thousands of small, reviewable PRs every day.

- **Best fit:** A standalone feature slice you can align on, ship, and fully understand in one sitting.
- **Skip the full loop:** 1–2 line fixes (just make the edit), or huge multi-part initiatives (slice them first).
- **Use `cw-walkthrough` & `dumb-it-down` standalone anytime:** Point `cw-walkthrough` at any unfamiliar file, commit, or PR diff, or point `dumb-it-down` at any technical doc/RFC with zero setup.

---

## Artifacts & Configuration

CW keeps its footprint transparent and under your control:

| Path / Env Var | Purpose |
| --- | --- |
| `.cw/` | Workspace directory storing all slice artifacts (`design.md`, `build-design.md`, state). Add `/.cw/` to `.gitignore`, and freely export `build-design.md` or saved walkthroughs into your repo's `docs/` whenever worth keeping. |
| `.cw/config.yaml` | Optional project-level workflow runner config (distinct from user-level `cw-prefs`). Configure `design.adversarial_review.command` and `build.verifier.command` (both read prompt from `stdin` and write output to `stdout`; `build.verifier.command` takes precedence over `CW_VERIFIER_CMD`, and empty/absent defaults to a clean-context read-only host sub-agent). |
| `~/.config/cw/prefs/` | Your personal Markdown preferences (`design.md`, `build.md`, `walkthrough.md`)—editable directly anytime (override location with `CW_PREFS_DIR`). |
| `CW_VERIFIER_CMD` | Optional external headless CLI command to run **cross-model adversarial review** during `cw-build`. |

---

## See It in Action

A complete **Design → Build → Walkthrough** run on a zero-dependency TypeScript library module ([`proration-refund`](https://github.com/benjis/CW-Demos/tree/main/proration-refund)):

| Stage | Artifact | What to Look For |
| --- | --- | --- |
| **0. Task** | [`task.md`](https://github.com/benjis/CW-Demos/blob/main/proration-refund/task.md) ([中文](https://github.com/benjis/CW-Demos/blob/main/proration-refund/task.zh-CN.md)) | Minimal business requirements—no implementation hints, leaving precision, edge cases, and API design to `cw-design`. |
| **1. Design** | [`design.md`](https://github.com/benjis/CW-Demos/blob/main/proration-refund/.cw/slices/proration-refund/design.md) | Plain-language decisions, integer-cent & timezone-free API trade-offs, and folded `Agent Guardrails`. |
| **2. Build** | [`build-design.md`](https://github.com/benjis/CW-Demos/blob/main/proration-refund/.cw/slices/proration-refund/build-design.md) · [`proration-refund.ts`](https://github.com/benjis/CW-Demos/blob/main/proration-refund/src/proration-refund.ts) | `Structural Delta`, 1-to-1 grouped verification checklist (including full-year PBT invariants), folded machine evidence, and the generated source code. |
| **3. Walkthrough** | [`walkthrough.md`](https://github.com/benjis/CW-Demos/blob/main/proration-refund/.cw/slices/proration-refund/walkthrough.md) | Code-first inline peek (`<details>`), real test data transformations (`// ↳`), counterfactual checks (`// !`), and `[TypeScript→Ruby]` syntax bridging. |
| **4. Prefs (Optional)** | [`cw-prefs/build.md`](https://github.com/benjis/CW-Demos/blob/main/cw-prefs/build.md) · [`cw-prefs/walkthrough.md`](https://github.com/benjis/CW-Demos/blob/main/cw-prefs/walkthrough.md) ([Why?](https://github.com/benjis/CW-Demos/blob/main/cw-prefs/README.md)) | Personal preferences explaining why the generated TypeScript favors explicit control flow and why the walkthrough uses Ruby analogies. |

---

## Installation

Pick your agent harness:

<details>
<summary><strong>Claude Code (Native Plugin)</strong></summary>

```bash
claude plugin marketplace add benjis/Comprehension-Workflow
claude plugin install cw@comprehension-workflow
```

Invoke core skills via `/cw:cw-design`, `/cw:cw-build`, `/cw:cw-walkthrough`, and `/cw:cw-prefs` (plus optional `/cw:cw-discover`, `/cw:cw-slices`, and on-demand `/cw:dumb-it-down`).

</details>

<details>
<summary><strong>OpenAI Codex CLI (Native Plugin)</strong></summary>

```bash
codex plugin marketplace add benjis/Comprehension-Workflow
codex plugin add cw@comprehension-workflow
```

</details>

<details>
<summary><strong>OpenCode / Antigravity / Any Agent Skills Harness (<code>npx skills add</code>)</strong></summary>

OpenCode natively discovers skills in `.opencode/skills/`, `~/.config/opencode/skills/`, `.agents/skills/`, and `.claude/skills/`:

```bash
# Core loop + prefs:
npx skills add benjis/Comprehension-Workflow --skill cw-design cw-build cw-walkthrough cw-prefs
# Optional upstream planning & on-demand explainer skills:
npx skills add benjis/Comprehension-Workflow --skill cw-discover cw-slices dumb-it-down
```

</details>

<details>
<summary><strong>DeepSeek Harness (DSH Plugin)</strong></summary>

Installs and mounts all skills automatically (core loop + optional `cw-discover`, `cw-slices`, and `dumb-it-down`):
- **CLI:** `dsh plugin add dsh-comprehension-workflow`
- **Desktop:** **Settings → Plugins → Add plugin** → `dsh-comprehension-workflow`

</details>

<details>
<summary><strong>Direct Copy (Offline / Custom Harness)</strong></summary>

Clone this repo and copy `skills/cw-{design,build,walkthrough,prefs}` (and optionally `cw-{discover,slices}` and `dumb-it-down`) into your harness's skills directory (e.g., `.agents/skills/`, `.opencode/skills/`, `.claude/skills/`, or `~/.agents/skills/`). Each skill is self-contained—no `npm install` needed in target projects.

</details>

---

## Reference

<details>
<summary><strong>Development & Local Testing</strong></summary>

All 4 scripted skills are written in TypeScript (`src/cw-*/*.mts`), compiled to zero-dependency ESM (`skills/cw-*/scripts/*.mjs`), linted with Biome, and tested with Vitest (the optional `cw-discover` and `cw-slices` skills are pure Markdown):

```bash
npm ci
npm run check   # build -> typecheck -> check:manifests -> biome lint -> vitest
```

</details>

<details>
<summary><strong>Related Research (2026)</strong></summary>

CW grew out of day-to-day engineering practice. Along the way, its core ideas lined up closely with 2026 research in AI-assisted software engineering:

| CW Practice | Related Research (2026) | Connection |
| --- | --- | --- |
| **Focused designs & `build-design.md`** | • Tavantzis et al., [*Cognitive Debt in the GenAI Era*](https://arxiv.org/abs/2610.37888)<br>• Mitchell et al., [*AI Agents Push Humans Out of the Loop*](https://arxiv.org/abs/2608.23642) | Counters cognitive debt and rubber-stamp reviews with review-sized slices and folded noise. |
| **Independent diff review** | • Cannavale et al., [*Specification-Driven Governance for Fairness-by-Design in Agentic Software Engineering*](https://arxiv.org/abs/2611.03231) | Keeps implementation traceable to the agreed design and catches test cheating or scope creep before sign-off. |
| **Read-only code walkthroughs** | • Vineis et al., [*Explaining AI Agents Through Execution Traces*](https://arxiv.org/abs/2609.06063) | Grounds code explanations in real source and real test data without touching your workspace. |
| **Human-approved `cw-prefs`** | • Yan et al., [*From Watching to Steering (VibeTrace)*](https://arxiv.org/abs/2611.04466) | Closes the observe → steer → improve loop while requiring your explicit approval on every change. |

</details>

---

Issues and feedback are welcome via [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues) · Licensed under the [MIT License](LICENSE.md).
