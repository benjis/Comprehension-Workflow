# Comprehension Workflow

**English** · [简体中文](README.zh-CN.md)

**Ship at AI speed without losing control of your codebase.**

AI coding agents can generate a thousand lines of code in five minutes—and leave you spending two hours figuring out what they actually changed, what hidden assumptions they made, and whether the tests prove anything.

**Comprehension Workflow (CW)** fixes that with a lightweight, engineer-first loop: approve a concise design first, let the agent implement and independently verify on a dedicated branch, then review with a debugger-style walkthrough. **You only step in twice: before coding and after verification.**

---

## Try It in 30 Seconds

**Prerequisites:** Git, Ruby 3.3+, Node.js 22.20+, and a coding agent (Codex, Claude Code, OpenCode, or DeepSeek Harness).

### Install via Skills CLI
```bash
npx skills add benjis/Comprehension-Workflow --skill cw
```

<details>
<summary>More install options (Global, specific agent, pinned tag, DeepSeek Harness)</summary>

- **Global install** (all projects): `npx skills add benjis/Comprehension-Workflow --skill cw --global`
- **Target a specific agent** (`codex`, `claude-code`, `opencode`): `npx skills add benjis/Comprehension-Workflow --skill cw --agent codex`
- **Pin a release tag**: `npx skills add benjis/Comprehension-Workflow@v0.6.3 --skill cw`
- **Local clone**: `npx skills add /path/to/Comprehension-Workflow --skill cw`
- **DeepSeek Harness (DSH)**:
  - CLI: `dsh plugin add dsh-comprehension-workflow`
  - Desktop: **Settings → Plugins → Add plugin** → `dsh-comprehension-workflow`

</details>

### Zero-Friction First Run
Start a new agent session and try either entry point:

```text
# Zero ceremony — works standalone on any existing repo (read-only)
$cw walkthrough PaymentProcessor#process
$cw walkthrough staged diff

# Or deliver a scoped feature end-to-end
$cw start implement idempotent refunds
```

*(Use `$cw` in Codex, `/cw` in Claude Code, `@cw` in OpenCode, or natural-language `cw ...` in DSH / any agent. Run `cw version` to confirm your installed version.)*

---

## How It Works

```mermaid
flowchart TD
    design["Design"] --> design_review{"1. Human Design Review"}
    design_review -->|Feedback| design
    design_review -->|Approve| requirement_extraction

    subgraph autonomous["Autonomous After Approval"]
        requirement_extraction["Extract Requirements"] --> test_preparation["Prepare Acceptance Tests"]
        test_preparation --> implementation["TDD Implementation"]
        implementation --> verification["Independent Verification"]
    end

    verification -->|Fix| implementation
    verification -->|Design Flaw| design
    verification -->|Conformant| verified_review{"2. Verified Developer Review"}
    verified_review -.-> walkthrough["Debugger Walkthrough (Optional)"]
    walkthrough -.->|Return| verified_review
    verified_review -->|Refine| implementation
    verified_review -->|Finish| complete(["Complete"])

    design_review -.-> learning["cw learn (Optional)"]
    verified_review -.-> learning
    walkthrough -.-> learning
```

1. **Align on a scannable design.** The agent drafts a crisp Markdown design (`v1.md`)—you can edit it directly on disk, send **Feedback** (with exact diffs across revisions), or **Approve** to lock the contract.
2. **Hands-off implementation & verification.** Once approved, the agent extracts behavioral requirements, prepares Acceptance Tests, implements via TDD on a dedicated branch (adding public-interface Unit Tests for new behavioral classes), and hands the exact commit to an independent verifier.
3. **Review with full visibility.** After verification passes, CW syncs a standalone `build-design.md` (when there is a structural delta) and pauses at **Verified Developer Review** with exact test coverage counts.
4. **Walkthrough, refine, learn, or finish.** Run a quick `cw walkthrough`, request a behavior-preserving `cw refine` (automatically re-verified), save reusable preferences via `cw learn`, or reply `Finish`.

---

## Why Engineers Use CW

### 1. Design Drafts Built for Human Sign-Off (+ Living `build-design.md`)
- **No walls of text**: Every draft keeps the human sign-off surface scannable (~1.5 screens)—Goals & Usage, a Skeleton with explicit `Input:` / `Output:` concrete examples (before any conditional Mermaid diagram), `Core Invariants (Max 3–5)`, only genuinely debatable `Product-Decision Edge Cases`, and `Assumptions & Trade-offs` (assumptions first, One-Way Door trade-offs second).
- **Collapsed `Agent Guardrails`**: Out-of-scope fences, technical-defensive test checklists, reversible local choices, and verbose payload schemas live in inline `<details>` blocks—binding for the agent, out of your way during review.
- **No rotting design docs**: When implementation introduces new internal classes or structure, CW re-reads the verified commit and generates a standalone `build-design.md` with a status-badged `Structural Delta` (`🟢 As Designed`, `🔵 Added`, `🟡 Modified`, `🔴 Removed`), skeleton `diff`, `<details>`-folded unchanged sections, and a 1:1 **`Verification & Coverage` matrix (`✅ Tested` / `⚠️ Not Tested`)** ready to drop into a PR.

### 2. Layered TDD & Independent Verification
- **Acceptance + public-only Unit Tests**: End-to-end Acceptance Tests verify the approved contract; isolated Unit Tests cover every newly introduced behavioral class through its **public interface only** (no coupling to `private` methods).
- **Break the echo chamber**: An independent verifier checks the actual source code, test layering, and real execution logs directly against the locked `Approved Design` and Git commit. Only a `conformant` result reaches your review.

### 3. Debugger-Style Code Walkthroughs (`cw walkthrough`)
- **Chat-first, ~1–1.5 screens**: Instead of paraphrasing every line or dumping stale docs into your repo, `cw walkthrough <target>` acts like a senior engineer stepping through a live debugger—3–5 high-value breakpoints, a **State-Delta table**, 15–30 line excerpts with inline comments directly above key lines, a collapsible `<details>` edge path, and 2–3 interactive **Step Into** follow-ups.
- **Standalone & read-only**: Works on any class, method, commit, or staged diff outside a workflow slice, and only exports to Markdown if you explicitly ask. See the [Walkthrough Guide](skills/cw/references/walkthrough/walkthrough.md).

### 4. Self-Improving Personal Policies (`cw learn`)
- **Adapts to how you read and write code**: Store Markdown preferences in `~/.config/comprehension-workflow/` (or `CW_PERSONAL_POLICY_DIR`). CW auto-discovers flat and layered files across `policies/design*.md`, `policies/implementation*.md`, language policies (`policies/ruby.md`, `policies/ruby_*.md`, `policies/implementation/ruby/*.md`), and `policies/walkthrough*.md`, reporting `loaded_policies` at phase entry.
- **One-step `cw learn`**: Turn any review or walkthrough feedback into a rule-append or edit proposal with an exact `diff -u` preview. Policies only change after you explicitly accept the digest—and apply automatically from the next slice onward. See the [Policy Guide](skills/cw/references/personal-comprehension-policy.md).

---

## See It in Action

Here is a real feature slice (**Ticket 06: Bilingual Onboarding**) built in [Comprehension-Code](https://github.com/benjis/Comprehension-Code) using CW:

1. **Design Alignment *(Human-in-the-Loop)*:**
   > **You:** `$cw start Add bilingual (en/zh) onboarding support and fix multi-line code indentation`  
   > **CW:** Drafts `versions/v1/v1.md` and pauses for **Human Design Review**.  
   > **You:** `Feedback: add a concrete terminal layout example in Usage, and keep OnboardCommand#initialize under 5 parameters.`  
   > **CW:** Revises into `v2.md` with an exact diff.  
   > **You *(optional)*:** `$cw learn Always include a concrete terminal layout example for CLI slices.`  
   > **You:** `Approve`

2. **Implementation & Verification *(Auto-Piloted)*:**
   CW extracts requirements (`BR-001`–`BR-010`), writes failing Acceptance + Unit tests, implements via TDD on a dedicated branch, commits, and hands off to the independent verifier. Once `conformant`, CW syncs `build-design.md` (when there is a structural delta) and pauses at **Verified Developer Review**.

3. **Review, Refine, Learn, or Finish *(Human-in-the-Loop)*:**
   - **Walkthrough:** `$cw walkthrough OnboardCommand#call` for a quick debugger trace instead of reading raw diffs.
   - **Refine:** `$cw refine rename locale file to ruby_v1_zh.yml` — updates code and automatically re-runs independent verification.
   - **Learn:** Save any recurring preference permanently to your personal policy (for example, how `cw learn` customized walkthrough formatting in an early `v0.6.1` session—a style later promoted to the `v0.6.3` default):

   ![Before and after cw learn on a code walkthrough](images/walkthrough-before-after.png)

   - **Finish:** Reply `Finish` to seal and archive the slice.

---

## When to Use CW (Slice Sizing)

CW focuses strictly on turning a **well-scoped slice** into **verified, comprehensible code**—it does not replace upstream brainstorming, spec writing, or ticket breakdown.

- **Best fit**: A coherent feature unit you can review in one sitting without cognitive overload.
- **Skip the full loop for**: Trivial 1–2 line edits (just edit directly), or massive multi-epic tasks (break them into smaller slices first).

---

## Commands Reference

| Command | Purpose |
| --- | --- |
| `cw` / `cw status` | Show workflow progress, current stage, actions, evidence, and `build_design` status. |
| `cw start <goal>` | Start a new implementation slice. |
| `cw resume` | Resume a saved slice in its working directory. |
| `cw design` | Draft, revise, or resume a pending design review. |
| `cw refine <changes>` | Refine verified code and automatically re-run independent verification. |
| `cw walkthrough <target>` | Chat-first debugger walkthrough of a file, method, commit, diff, or slice. |
| `cw learn <feedback>` | Turn reusable feedback into a diff-backed personal policy proposal. |
| `cw policy [phase]` | Inspect active policy files, rules, and any `ignored_files`. |
| `cw init` | Initialize default personal policy files in your policy directory. |
| `cw version` / `cw help` | Show installed CW version or list commands. |

For details on the underlying Ruby CLI, see the [Interaction Guide](skills/cw/references/interaction.md).

---

## Companion Project: Comprehension-Code

Want AI-generated Ruby code to match your personal reading style from line one? Pair CW with **[Comprehension-Code](https://github.com/benjis/Comprehension-Code)**—a quick set of binary style choices that exports your readability policy and linter config straight into CW's policy directory.

---

## Development & Packaging

Test your local checkout (including uncommitted changes) in a separate project:

```bash
bin/dev-install ~/Sources/example-project
cat ~/Sources/example-project/.agents/skills/cw-dev/DEV-BUILD
bin/dev-uninstall ~/Sources/example-project
```

Rebuild and verify the public Skill package:

```bash
ruby bin/release --build
ruby bin/release --check
```

Workflow artifacts are stored under `.comprehension-workflow/` in the target project (kept Git-ignored by default).

## Feedback & License

Issues and feedback are welcome via [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues).  
Licensed under the [MIT License](LICENSE.md).
