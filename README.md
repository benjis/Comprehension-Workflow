# Comprehension Workflow

**English** · [简体中文](README.zh-CN.md)

**An AI coding workflow built for engineers, with human comprehension as the #1 rule.**

AI coding agents can spit out a thousand lines of code in five minutes—and then leave you spending two hours figuring out what they actually changed, why they changed it, what silent assumptions they made, and whether the tests actually prove anything.

**Comprehension Workflow (CW)** fixes this with **four standalone, zero-dependency skills** (`cw-design`, `cw-build`, `cw-walkthrough`, `cw-learn`). It puts your understanding first, focusing strictly on the tight **Design → Build → Walkthrough + Learn** loop—without forcing ticket management or heavy planning frameworks on you. And the more you use it, the better it adapts to your engineering taste.

**Prerequisites:** Git and **Node.js 18+** (zero runtime dependencies).

---

## How It Works

```mermaid
flowchart LR
    design["cw-design<br/>Align on a 1.5-Screen Design"] --> build["cw-build<br/>Hands-Off TDD &<br/>Independent Verification"]
    build --> walkthrough["cw-walkthrough<br/>Read-Only Layered<br/>Code Walkthrough"]
    design -.-> learn["cw-learn<br/>Capture Your Personal<br/>Engineering Taste"]
    build -.-> learn
    walkthrough -.-> learn
```

### 1. `cw-design` — Review a One-Page Design, Focus on Decisions That Matter
Skip bloated specs and rubber-stamp reviews. Get a single design doc that works for both you and your AI agent.
- **Readiness Gate & Causal 5-Section Flow (~1.5 Screens):** Pushes back early on oversized slices or missing core behavior, then puts the decisions humans actually care about in causal order—`Goal & Scope`, `Usage`, `Business Rules`, `Assumptions & Trade-offs`, and `Architecture & Data` (with `Blast Radius` split into `Touch / Modify` and `Prune / Retire`).
- **Anti-Bloat & Visible Deliverables:** Enforces Single-Caller Ban, No Speculative Knobs, and active pruning of adjacent dead code. Core behavior, prompts, templates, and user-facing copy stay visible in `Business Rules`, while secondary mechanical details fold into `<details>Agent Guardrails</details>`.
- **Edit Directly or Give Feedback:** Tweak the draft yourself in your editor anytime before approving, or leave quick feedback and let the agent revise it.

### 2. `cw-build` — Hands-Off TDD, Blast Radius Gate & 1+1 Clean-Context Review
Once the design looks right, hand the keyboard to the agent and let it do the heavy lifting.
- **Contract-Driven TDD & Engineering Discipline:** Runs dual-layer TDD (with conditional Property-Based Testing for math, round-trip, and state-machine invariants), stops on policy gaps instead of guessing, enforces a 3-round retry circuit breaker, and runs a deterministic `check_blast_radius.mjs` gate right after committing.
- **1+1 Clean-Context Verification (with Cross-Model Option):** A single fresh read-only subagent (or external headless CLI via `CW_VERIFIER_CMD`) verifies `git diff` against the approved design—checking contract violations, **test cheating**, **scope creep / silent regressions**, **Single-Caller Ban**, and **`Prune / Retire` cleanup** with anti-nitpick calibration—and produces the as-built doc on PASS.
- **Slimmed, Bilingual `build-design.md`:** Strips construction-phase `Agent Guardrails` and delivers a scannable as-built record with `Structural Delta`, a grouped 1-to-1 `Verification & Coverage` checklist, and 🟢 Added / 🟡 Modified / 🔴 Pruned `Delivered Files`.

### 3. `cw-walkthrough` — Code-First Zero-Jump Inline Peek
Since the build step runs like a black box, you need a fast way to understand how the code actually works—so you can open a PR with confidence instead of blindly hitting approve.
- **Real Code First, Zero Jumping:** Jumps straight into the real entry-point source code (with a 3–5 line call map only for multi-file slices) and embeds key callees right below the call line inside default-collapsed `<details>↳ Peek ...</details>` blocks—skipping trivial helpers and never duplicating `build-design.md`.
- **High-Signal Annotations Only:** Forbids obvious line-by-line narration; annotates only real test data transformations (`// ↳`), implicit logic & counterfactuals (`// !`), and optional cross-language syntax bridging (`// [TargetLang→FamiliarLang]`), ending with targeted `Step Into` entry points.
- **Zero Edits, Works Anywhere:** Strictly read-only on your workspace. Use it at the end of a CW slice, or point it at **any unfamiliar file, commit, or PR diff** in any repo with zero setup.

### 4. `cw-learn` — Make the Workflow Smarter Every Time You Use It
Turn your personal coding standards and review habits into reusable guidance across all your projects.
- **Plain Markdown You Own:** Saved by phase in `~/.config/cw/learnings/{design,build,walkthrough}.md` (for example: *"prioritize readability over clever shorthand during build"*, or *"keep security constraints visible in the design doc"*).
- **Stays Lean, Never Edits Silently:** Filters out one-off project quirks, merges overlapping rules, and cleans up stale ones so your prompts never bloat. It always shows you the exact diff and waits for your explicit OK before saving.

---

## End-to-End Demo

See a complete, real run of **Design → Build → Walkthrough** on a zero-dependency Ruby CLI ([`early-cancellation-refund-proration-cli`](https://github.com/benjis/CW-Demos/tree/main/early-cancellation-refund-proration-cli)):

| Stage | Artifact | What to Look For |
| --- | --- | --- |
| **1. Design** | [`design.md`](https://github.com/benjis/CW-Demos/blob/main/early-cancellation-refund-proration-cli/.cw/slices/refund-proration-cli/design.md) | Whiteboard-style plain language, collaboration skeleton, and collapsed `Agent Guardrails`. |
| **2. Build** | [`build-design.md`](https://github.com/benjis/CW-Demos/blob/main/early-cancellation-refund-proration-cli/.cw/slices/refund-proration-cli/build-design.md) | `Structural Delta`, 8/8 requirement verification matrix, and collapsed machine evidence. |
| **3. Walkthrough** | [`walkthrough.md`](https://github.com/benjis/CW-Demos/blob/main/early-cancellation-refund-proration-cli/.cw/slices/refund-proration-cli/walkthrough.md) | L1 cross-file execution spine + L2 inline `# ↳` data transformations and counterfactuals. |
| **4. Learn (Optional)** | [`learnings/build.md`](https://github.com/benjis/CW-Demos/blob/main/learnings/build.md) ([Why?](https://github.com/benjis/CW-Demos/blob/main/learnings/README.md)) | Optional personal readability policy—explains why the generated Ruby code favors explicit `if/else` and `return` over clever idioms. |

---

## Installation

### Option 1: DeepSeek Harness (DSH) Plugin
Installs and mounts all 4 skills automatically:
- **CLI:** `dsh plugin add dsh-comprehension-workflow`
- **Desktop:** **Settings → Plugins → Add plugin** → `dsh-comprehension-workflow`

### Option 2: Skills CLI (`npx skills add`)
Works with Claude Code, Antigravity, Codex, OpenCode, or any Agent Skills harness:

```bash
npx skills add benjis/Comprehension-Workflow --skill cw-design cw-build cw-walkthrough cw-learn
```

### Option 3: Direct Copy (Any Agent Harness)
Clone this repo and copy `skills/cw-{design,build,walkthrough,learn}` into your harness's skills directory (e.g., `.agents/skills/`, `.claude/skills/`, or `~/.agents/skills/`). Each skill is self-contained—no `npm install` needed in target projects.

---

## When to Use CW

CW turns a **well-scoped feature** into **verified, easy-to-understand code**.

- **Best fit:** A standalone feature slice you can align on, ship, and fully understand in one sitting.
- **Skip the full loop:** 1–2 line fixes (just make the edit), or huge multi-part initiatives (break them into smaller slices first).
- **Use `cw-walkthrough` standalone anytime:** Get up to speed on any unfamiliar file, PR diff, or commit with zero setup.

---

## Configuration & Workspace Files

| Path / Env Var | Purpose |
| --- | --- |
| `.cw/` | Local workspace folder for active slice state, `design.md`, and `build-design.md` (add `/.cw/` to `.gitignore`). |
| `~/.config/cw/learnings/` | Your personal Markdown learnings for `design.md`, `build.md`, and `walkthrough.md` (override with `CW_LEARNINGS_DIR`). |
| `CW_VERIFIER_CMD` | Optional external headless CLI command for cross-model read-only review during `cw-build`. |

---

## Development

All 4 skills are written in TypeScript (`src/cw-*/*.mts`), compiled to zero-dependency ESM (`skills/cw-*/scripts/*.mjs`), linted with Biome, and tested with Vitest:

```bash
npm ci
npm run check   # build -> typecheck -> biome lint -> vitest
```

---

## Related Research

CW grew out of day-to-day engineering practice. Along the way, its core ideas lined up closely with 2026 research in AI-assisted software engineering:

| CW Practice | Related Research (2026) | Connection |
| --- | --- | --- |
| **1.5-screen designs & `build-design.md`** | • Tavantzis et al., [*Cognitive Debt in the GenAI Era*](https://arxiv.org/abs/2610.37888)<br>• Mitchell et al., [*AI Agents Push Humans Out of the Loop*](https://arxiv.org/abs/2608.23642) | Counters cognitive debt and rubber-stamp reviews with review-sized slices and folded noise. |
| **Independent diff review** | • Cannavale et al., [*Specification-Driven Governance for Fairness-by-Design in Agentic Software Engineering*](https://arxiv.org/abs/2611.03231) | Keeps implementation traceable to the agreed design and catches test cheating or scope creep before sign-off. |
| **Read-only layered walkthroughs** | • Vineis et al., [*Explaining AI Agents Through Execution Traces*](https://arxiv.org/abs/2609.06063) | Grounds code explanations in real source and real test data without touching your workspace. |
| **Human-approved `cw-learn`** | • Yan et al., [*From Watching to Steering (VibeTrace)*](https://arxiv.org/abs/2611.04466) | Closes the observe → steer → improve loop while requiring your explicit approval on every change. |

## Feedback & License

Issues and feedback are welcome via [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues).  
Licensed under the [MIT License](LICENSE.md).
