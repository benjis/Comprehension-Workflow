# Comprehension Workflow

[**English**](README.md) · [简体中文](README.zh-CN.md)

**Make AI-generated code easier to understand, review, and maintain.**

The harder it is to follow what generated code does and why, the harder it is to take responsibility for it. Comprehension Workflow (CW) gives developers clear checkpoints to understand, steer, and verify AI-assisted work.

## What We Believe

**Code generation is no longer the bottleneck. Comprehension is.**

AI coding agents can generate code faster than humans can understand it. As generation accelerates, the gap between what AI can produce and what developers can confidently review, maintain, and own continues to grow.

We believe:

- **Human comprehension does not scale at the speed of AI code generation.**
- **Comprehension should happen throughout software development, not just after the code is written.**
- **AI-generated code should be understandable by design, not by explanation alone.**
- **Code explanation should build a mental model, not merely narrate what the code does.**
- **Developers should understand the decisions and trade-offs behind the code they own.**
- **Comprehension is personal. AI-assisted development should adapt to the developer, not the other way around.**

Comprehension Workflow puts these beliefs into practice: developers approve a plain-language design before implementation, AI agents implement and independently verify code against that design, and developers can inspect, walk through, and refine the actual source whenever needed.

**AI writes the code. Humans must still understand it.**

## How CW Works

```mermaid
flowchart TD
    design["Design"] --> design_review{"Human Design Review"}
    design_review -->|Feedback| design
    design_review -->|Approve| requirement_extraction

    subgraph autonomous["Autonomous after Design Approval"]
        requirement_extraction["Requirements Extraction"] --> test_preparation["Test Preparation"]
        test_preparation --> implementation["Test-Driven Implementation"]
        implementation --> verification["Independent Verification"]
    end

    verification -->|Repair| implementation
    verification -->|Design Defect| design
    verification -->|Conformant| verified_review{"Verified Developer Review"}
    verified_review -.-> walkthrough["Walkthrough / Explain (optional)"]
    walkthrough -.->|Return to review| verified_review
    verified_review -->|Refine| implementation
    verified_review -->|Finish| complete(["Completed"])

    design_review -.-> learning["Personal Policy Learning (optional)"]
    verified_review -.-> learning
    walkthrough -.-> learning
```

1. **Review the design.** Start with a focused Implementation Slice. The agent drafts a plain-language Markdown design (`v1.md`) covering goals, usage examples, a Mermaid call-chain diagram with a concise code skeleton, key rules, and trade-offs. You can edit the draft directly on disk, give **Feedback** (reviewed via exact unified diffs between versions), or **Approve**. Approval locks that exact draft as the contract for the slice.
2. **Implement and verify.** After approval, the agent extracts requirements, prepares acceptance tests, implements with test-driven development on a dedicated Git branch, commits the candidate, and runs independent verification. Verification checks the code and test evidence directly against the Approved Design and exact Git commit. If a design defect is discovered, the slice returns to human Design Review.
3. **Walk through and understand the code (optional).** Explore the actual implementation with visual, debugger-style explanations—combining Mermaid mental models, step-by-step data transformation traces, and annotated source code. Ask follow-up questions to go as deep as you need. Walkthrough adapts to your personal preferences and also works standalone on any existing codebase.
4. **Refine or finish.** If the implementation is hard to follow or could be simpler, request a behavior-preserving refinement. Refined code goes through independent verification again. You can revisit the walkthrough, refine repeatedly, or finish directly. Reusable feedback can also be captured as a Personal Comprehension Policy update.

## Installation

You’ll need Git, Ruby 3.3, Node.js 22.20 or later, and a coding agent that can run commands in your project.

Install `cw` into your project directory using the Skills CLI:

```bash
npx skills add benjis/Comprehension-Workflow --skill cw
```

Common options:

- **Global install** (available across projects): `npx skills add benjis/Comprehension-Workflow --skill cw --global`
- **Target a specific agent** (e.g., `codex`, `claude-code`, `opencode`): `npx skills add benjis/Comprehension-Workflow --skill cw --agent codex`
- **Pin a release tag**: `npx skills add benjis/Comprehension-Workflow@v0.6.0 --skill cw`
- **Install from a local checkout**: `npx skills add /path/to/Comprehension-Workflow --skill cw`

Start a fresh agent session after installation, then verify the installed version with `cw version`.

## Quick Start

In Codex CLI or the IDE extension, invoke `$cw` with an optional command. Bare `$cw` shows the current status (or **Not Started** when no slice exists). If multiple slices match, pick the slice and checkout.

```text
$cw
$cw start Implement idempotent refunds
$cw status
$cw walkthrough PaymentProcessor#process
$cw learn from the feedback above
```

Claude Code uses `/cw`, and OpenCode documents `@cw` for explicit selection. Plain chat requests such as `cw status` rely on automatic Skill selection. [Codex invocation](https://learn.chatgpt.com/docs/build-skills) · [Claude Code invocation](https://code.claude.com/docs/en/skills) · [OpenCode invocation](https://opencode.ai/docs/skills/)

## CW Commands

| Chat command | What it does |
| --- | --- |
| `cw` or `cw status` | Show the workflow diagram or text view, current phase, available actions, evidence, and blockers. |
| `cw start <goal>` | Start a new Implementation Slice. |
| `cw resume` | Continue a saved slice in its checkout. |
| `cw design` | Draft, revise, or continue a pending design review when the selected slice allows it. |
| `cw refine <change>` | Improve a verified slice from its current baseline and re-verify the resulting commit. |
| `cw walkthrough <target>` | Explain actual source. Try `cw walkthrough TransactionProcessor#process` or `cw walkthrough staged diff`. |
| `cw learn <feedback>` | Propose an exact Personal Policy update based on reusable feedback. |
| `cw policy [design\|implementation\|walkthrough]` | Show Personal Policy configuration and active phase rules. |
| `cw init` | Create missing Personal Policy starter files in the active directory. |
| `cw version` | Show the installed CW package version. |
| `cw help` | Show the command list. |

See the [interaction guide](skill/references/interaction.md) for bundled Ruby CLI usage.

## Personal Comprehension Policy

Personal Comprehension Policy stores your reusable preferences in optional Markdown files.

| Policy file | Stage | Purpose |
| --- | --- | --- |
| `policies/design.md` | Design | Preferred structure, level of detail, terminology, and presentation of designs. |
| `policies/implementation.md` | Implementation | Language-independent preferences for readable code and clear behavior. |
| `policies/ruby.md` (or another language policy) | Implementation | Coding conventions and readability preferences for a specific language. |
| `policies/walkthrough.md` | Walkthrough | Preferred explanation order, depth, examples, and data traces. |

Run `cw init` to create starter files in `~/.config/comprehension-workflow/`. Existing files are preserved, and future sessions on the same host discover the directory automatically. Use `cw policy` to check the active directory or `cw policy design` to inspect Design rules.

Set `CW_PERSONAL_POLICY_DIR` in the agent's environment to use a custom directory (takes precedence over the default). Without a Personal Policy, CW uses its built-in standards. Run `cw learn from the design feedback above` to have the agent propose a reusable rule—your policy files only change after you explicitly accept the exact diff.

See the [policy guide](skill/references/personal-comprehension-policy.md) and [starter examples](examples/personal-comprehension-policy/README.md).

## On-Demand Walkthrough

In Codex, use `$cw walkthrough <target>` on a CW slice or any existing project. Walkthrough is read-only by default.

```text
$cw walkthrough PaymentProcessor#process
$cw walkthrough staged diff
```

See the [Walkthrough guide](skill/references/walkthrough/walkthrough.md) for supported targets.

## Development

Install your local checkout (including uncommitted changes) into a separate project for testing:

```bash
bin/dev-install ~/Sources/example-project
cat ~/Sources/example-project/.agents/skills/cw-dev/DEV-BUILD
bin/dev-uninstall ~/Sources/example-project
```

Run `bin/dev-install` again to update the managed copy; it validates the new bundle before replacing the previous one. Check `DEV-BUILD` for the source commit, branch, working tree status, and content digest.

Start a fresh session in the target project and select `$cw-dev` in Codex or `@cw-dev` in OpenCode. Both discover the project-local `.agents/skills/cw-dev` alongside user-wide `cw`.

To rebuild and verify the public package:

```bash
ruby bin/release --build
ruby bin/release --check
```

Workflow records live under `.comprehension-workflow/` in the target project. Review them before sharing.

## Feedback

Share feedback in [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues). Including your agent, environment, and a reproducible example helps us act on it faster.