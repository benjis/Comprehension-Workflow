# Comprehension Workflow

**English** · [简体中文](README.zh-CN.md)

**Ship at AI speed without losing control of your codebase.**

AI coding agents can generate a thousand lines of code in five minutes—and leave you spending two hours figuring out what they actually changed, what hidden assumptions they made, and whether the tests prove anything.

**Comprehension Workflow (CW)** fixes that with a lightweight loop: approve a short, clear design first; let the agent implement, write tests, and get checked by a separate verifier on its own branch; then step through what changed like a debugger. **You only step in twice: before coding and after verification.**

---

## Try It in 30 Seconds

**Prerequisites:** Git and Ruby 3.3+ (standard library only — **zero external gems**). You only need Node.js 22.20+ if installing via `npx skills add`. Works with Codex, Claude Code, OpenCode, or DeepSeek Harness.

<details>
<summary>Need Ruby 3.3+? (1-minute setup)</summary>

- **macOS (Homebrew)**: `brew install ruby` (then make sure Homebrew's Ruby bin is first on `PATH`)
- **macOS / Linux / WSL ([mise](https://mise.jdx.dev/))**: `mise use -g ruby@3.3`
- **Verify**: `ruby -v` (should print `ruby 3.3.x` or newer)

</details>

### Install via Skills CLI

```bash
npx skills add benjis/Comprehension-Workflow --skill cw
```

<details>
<summary>More install options (Global, specific agent, pinned tag, DeepSeek Harness)</summary>

- **Global install** (all projects): `npx skills add benjis/Comprehension-Workflow --skill cw --global`
- **Target a specific agent** (`codex`, `claude-code`, `opencode`): `npx skills add benjis/Comprehension-Workflow --skill cw --agent codex`
- **Pin a release tag**: `npx skills add benjis/Comprehension-Workflow@v0.6.5 --skill cw`
- **Local clone**: `npx skills add /path/to/Comprehension-Workflow --skill cw`
- **DeepSeek Harness (DSH)**:
  - CLI: `dsh plugin add dsh-comprehension-workflow`
  - Desktop: **Settings → Plugins → Add plugin** → `dsh-comprehension-workflow`

</details>

### First Run

Start a new agent session and try either entry point:

```text
# Zero setup: understand any existing codebase without changing a file
$cw walkthrough PaymentProcessor#process
$cw walkthrough staged diff

# Or deliver a small feature end-to-end
$cw design implement idempotent refunds
```

*(Use `$cw` in Codex, `/cw` in Claude Code, `@cw` in OpenCode, or plain `cw ...` in DSH / any agent. Run `cw version` to check your installed version.)*

---

## How It Works

```mermaid
flowchart TD
    design["Design"] --> design_review{"1. Approve Design"}
    design_review -->|Feedback| design
    design_review -->|Approve| requirement_extraction

    subgraph autonomous["Runs Automatically After Approval"]
        requirement_extraction["Break Down Requirements"] --> test_preparation["Write Acceptance Tests"]
        test_preparation --> implementation["TDD Implementation"]
        implementation --> verification["Independent Verification"]
    end

    verification -->|Fix| implementation
    verification -->|Design Flaw| design
    verification -->|Pass| verified_review{"2. Review Result"}
    verified_review -.-> walkthrough["Debugger Walkthrough (Optional)"]
    walkthrough -.->|Return| verified_review
    verified_review -->|Refine| implementation
    verified_review -->|Finish| complete(["Complete"])

    design_review -.-> learning["cw learn (Optional)"]
    verified_review -.-> learning
    walkthrough -.-> learning
```

1. **Agree on the design.** The agent writes a short Markdown draft (`v1.md`). Edit it directly, send feedback (revisions include an exact `diff`), or reply `Approve` to lock it in.
2. **Hands-off coding and verification.** After approval, the agent breaks down requirements, writes tests first, implements via TDD on its own branch, and hands the exact commit to an independent verifier.
3. **Review with evidence.** Once verification passes, CW generates a final `build-design.md` showing the exact commit, what changed from the original design, and which tests cover each requirement.
4. **Walkthrough, refine, learn, or finish.** Run `cw walkthrough` to inspect the code, `cw implement` to make refinements (re-verified automatically), `cw learn` to save preferences, or reply `Finish` (with an option to export `build-design.md` to `docs/designs/<slice-id>.md` for your PR).

---

## Why Engineers Use CW

### 1. Review a one-page design, not a wall of code
- **Short by default.** Drafts stay around 1.5 screens and keep only the 4 things you need to decide up front: what it does, how it is used, hard rules, and key assumptions or trade-offs.
- **Skip the noise; the AI still obeys it.** Everything you don't need to babysit (out-of-scope boundaries, defensive test checklists, reversible local choices) is folded inside `<details>` blocks. You can ignore them while reviewing, and the agent still has to follow them.
- **Always ends with a final design doc.** After every passing verification, CW reads the real commit and writes `build-design.md`—recording the commit SHA, any structural changes from the draft (or confirming there were none), and test coverage for every requirement. At `Finish`, you can export it to `docs/designs/<slice-id>.md` to commit with your PR, while `.comprehension-workflow/` stays gitignored.

### 2. A second AI checks the first AI's work
- **End-to-end + public-interface unit tests.** Acceptance tests lock down behavior; every new class with logic gets unit tests covering its public methods only, making future refactors safe.
- **No more "I wrote it, tested it, and declared victory."** An independent verifier inspects the actual commit, source code, and test logs against the approved design. Only a passing result reaches you.

### 3. Understand changes by stepping through them (`cw walkthrough`)
- **Chat-first, ~1 screen.** Instead of summarizing every line or dumping docs into your repo, `cw walkthrough <target>` picks 3–5 key points, shows how data changes step by step in a table, includes 15–30 lines of inline-annotated code, and ends with 2–3 follow-up targets to drill into.
- **Grounded in real runs when possible.** If the repo has runnable tests, CW quietly borrows one representative test to capture real runtime data, then resets the working tree back to clean. When no test can run, it tells you clearly up front that the explanation is static. See the [Walkthrough Guide](skills/cw/references/walkthrough/walkthrough.md).

### 4. It learns how you like to read code (`cw learn`)
- **Plain Markdown you own.** Preferences live in `~/.config/comprehension-workflow/` (or `CW_PERSONAL_POLICY_DIR`). Read and edit them anytime.
- **One line to save a habit.** Turn review or walkthrough feedback into an exact `diff -u` proposal with `cw learn`. Nothing is saved until you explicitly approve it, and it applies automatically from the next slice onward. See the [Policy Guide](skills/cw/references/personal-comprehension-policy.md).

---

## See It in Action

Here is a real feature slice (**Ticket 06: Bilingual Onboarding**) built in [Comprehension-Code](https://github.com/benjis/Comprehension-Code) with CW:

1. **Design Alignment *(you decide)*:**
   > **You:** `$cw design Add bilingual (en/zh) onboarding support and fix multi-line code indentation`  
   > **CW:** Writes `versions/v1/v1.md` and pauses for your review.  
   > **You:** `Feedback: add a concrete terminal layout example in Usage, and keep OnboardCommand#initialize under 5 parameters.`  
   > **CW:** Revises into `v2.md` with an exact diff.  
   > **You *(optional)*:** `$cw learn Always include a concrete terminal layout example for CLI slices.`  
   > **You:** `Approve`

2. **Implementation & Verification *(automatic)*:**
   CW extracts requirements (`BR-001`–`BR-010`), writes failing tests, implements via TDD on a dedicated branch, commits, and hands off to the independent verifier. Once verification passes, CW generates `build-design.md` and pauses for your final review.

3. **Walkthrough, Refine, Learn, or Finish *(you decide)*:**
   - **Walkthrough:** `$cw walkthrough OnboardCommand#call` to step through the core logic instead of reading raw diffs.
   - **Refine:** `$cw implement rename locale file to ruby_v1_zh.yml` — updates the code and automatically re-runs independent verification.
   - **Learn:** Save recurring preferences with `$cw learn` (below is an early `v0.6.1` example customizing inline comments, later promoted to the built-in default):

   ![Before and after cw learn on a code walkthrough](images/walkthrough-before-after.png)

   - **Finish:** Reply `Finish` to archive the slice (and optionally export `build-design.md` to `docs/designs/`).

---

## When to Use CW

CW turns a **well-scoped feature** into **verified, easy-to-understand code**. It doesn't replace brainstorming, spec writing, or ticket breakdown.

- **Best fit**: A clear, review-sized feature you can sign off on in one sitting.
- **Skip the full loop**: 1–2 line edits (just make the edit), or huge multi-part tasks (split them into smaller slices first).

---

## Commands Reference

| Command | Purpose |
| --- | --- |
| `cw` / `cw status` | Show progress, next actions, test evidence, and `build_design` status. |
| `cw design [goal]` | Start a new slice, or draft, revise, and resume a design review. |
| `cw implement [changes]` | Resume implementation/verification, or refine a verified slice and re-verify it. |
| `cw walkthrough [target]` | Debugger-style walkthrough of the active slice, file, method, commit, or diff. |
| `cw learn <feedback>` | Turn reusable feedback into a diff-backed policy update proposal. |
| `cw policy [phase]` | Inspect active policy files and rules. |
| `cw policy init` | Create default starter files in your policy directory. |
| `cw version` | Show installed CW version. |

For details on the underlying Ruby CLI, see the [Interaction Guide](skills/cw/references/interaction.md).

---

## Companion Project: Comprehension-Code

Want AI-generated Ruby code to match your reading style from line one? Pair CW with **[Comprehension-Code](https://github.com/benjis/Comprehension-Code)**—answer a few quick binary style questions to export a readability policy and linter config straight into CW's policy directory.

---

## Development & Packaging

Try your local checkout (including uncommitted changes) in another project:

```bash
bin/dev-install ~/Sources/example-project
cat ~/Sources/example-project/.agents/skills/cw-dev/DEV-BUILD
bin/dev-uninstall ~/Sources/example-project
```

Sync `VERSION`, `CHANGELOG.md`, and `SHA256SUMS`, and verify the single-source `skills/cw/` package:

```bash
ruby bin/release --build
ruby bin/release --check
```

Workflow files are stored under `.comprehension-workflow/` in the target project (Git-ignored by default).

---

## Related Research & Background

CW grew out of day-to-day engineering practice rather than an academic study. Along the way, several of its ideas lined up with—or deliberately diverged from—2026 research in AI-assisted software engineering:

| CW Practice | Related Research (2026) | How It Connects |
| --- | --- | --- |
| **1.5-screen drafts, folded guardrails, & mandatory `build-design.md`** | • Tavantzis et al., [*Cognitive Debt in the GenAI Era*](https://arxiv.org/abs/2610.37888) (`arXiv:2610.37888`)<br>• Mitchell et al., [*AI Agents Push Humans Out of the Loop*](https://arxiv.org/abs/2608.23642) (`arXiv:2608.23642`) | Counters cognitive debt and rubber-stamp reviews with review-sized slices, clear approval gates, and progressive disclosure. |
| **SHA-256 design locking & independent verifier gate** | • Cannavale et al., [*Specification-Driven Governance for Fairness-by-Design in Agentic Software Engineering*](https://arxiv.org/abs/2611.03231) (`arXiv:2611.03231`) | Acts on the finding that specs make intent traceable, not automatically enforced: CW blocks completion until an independent verifier passes and `build-design.md` is current. |
| **Runtime-grounded walkthroughs via real test runs** | • Vineis et al., [*Explaining AI Agents Through Execution Traces*](https://arxiv.org/abs/2609.06063) (`arXiv:2609.06063`) | Grounds explanations in real traces to avoid guesswork; CW applies this to the *target program itself* and resets the repo afterward. |
| **Human-approved `cw learn` policy updates** | • Yan et al., [*From Watching to Steering (VibeTrace)*](https://arxiv.org/abs/2611.04466) (`arXiv:2611.04466`) | Shares the observe → steer → improve loop, but avoids silent auto-edits—every policy change requires approving an exact `diff -u`. |

## Feedback & License

Issues and feedback are welcome via [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues).  
Licensed under the [MIT License](LICENSE.md).
