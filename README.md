# Comprehension Workflow

[**English**](README.md) · [简体中文](README.zh-CN.md)

**Make AI-generated code easier to understand, review, and maintain.**

The harder it is to follow what generated code does and why, the harder it is to take responsibility for it. Comprehension Workflow (CW) gives developers clear points to understand and guide the work.

## What We Believe

**Code generation is no longer the bottleneck. Comprehension is.**

AI coding agents can generate code faster than humans can understand it. As code generation accelerates, the gap between what AI can produce and what developers can confidently review, maintain, and take responsibility for continues to grow.

We believe:

- **Human comprehension does not scale at the speed of AI code generation.**
- **Comprehension should happen throughout software development, not just after the code is written.**
- **AI-generated code should be understandable by design, not explanation alone.**
- **Code explanation should build understanding, not merely describe what the code does.**
- **Developers should understand the decisions and trade-offs behind the code they own.**
- **Comprehension is personal. AI-assisted development should adapt to the developer, not the other way around.**

Comprehension Workflow puts these beliefs into practice. Developers approve a comprehensible design before implementation, AI agents generate and verify code against that design, and developers can explore, question, and refine the actual source whenever needed.

**AI writes the code. Humans must still understand it.**

## How CW Works

```mermaid
flowchart TD
    design["Design"] --> design_review{"Human Design Review"}
    design_review -->|Clarify or reject| design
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

1. **Review the design.** Start with a focused Implementation Slice. The agent drafts its behavior, method contracts, data shapes, and key trade-offs. In the browser, annotate the draft and choose **Submit Feedback**, **Reject with Reason**, or **Approve Design**. Approval makes that exact draft the contract for the slice.
2. **Implement and verify.** After approval, the agent extracts requirements, prepares acceptance tests, implements with test-driven development, and runs independent verification. Acceptance tests check observable behavior. Unit tests check component behavior where applicable. Verification checks the evidence against the Approved Design and ties the result to the exact source. A design defect returns to human Design Review.
3. **Walk through and understand the code (optional).** Explore the actual implementation with AI-guided explanations of its responsibilities, method contracts, execution paths, state changes, and design decisions. Ask questions and follow the code as deeply as you need. Walkthrough adapts to your understanding preferences and can also be used independently on any existing codebase.
4. **Refine or finish.** If the implementation is difficult to understand or could be simpler, request a refinement while preserving the Approved Design. Changes go through independent verification again. You can revisit the walkthrough, refine repeatedly, or finish directly without a walkthrough. Reusable feedback can also become a proposed Personal Comprehension Policy improvement.

## Quick Start

You’ll need Git, Ruby 3.3, Node.js 22.20 or later, and a coding agent that can run commands in your project.

Install `cw` from your project directory.

```bash
npx skills add benjis/Comprehension-Workflow --skill cw
```

Use `--global` for a user-wide install or `--agent` to select an agent. For a local checkout, pass its path in place of `benjis/Comprehension-Workflow`. Start a fresh agent session after installation.

In Codex CLI or the IDE extension, select the `$cw` Skill mention and optionally add a command. Bare `$cw` shows status, including **Not Started** when there are no records. If several slices match, choose the slice and checkout.

```text
$cw
$cw start Implement idempotent refunds
$cw status
$cw walkthrough PaymentProcessor#process
$cw learn from the feedback above
```

Claude Code uses `/cw` and OpenCode documents `@cw` for explicit selection. Plain chat requests such as `cw status` rely on automatic Skill selection. [Codex invocation](https://learn.chatgpt.com/docs/build-skills) · [Claude Code invocation](https://code.claude.com/docs/en/skills) · [OpenCode invocation](https://opencode.ai/docs/skills/)

## CW Commands

| Chat command | What it does |
| --- | --- |
| `cw` or `cw status` | Show the workflow diagram or text view, current phase, available actions, evidence, and blockers. |
| `cw start <goal>` | Start a new Implementation Slice. |
| `cw resume` | Continue a saved slice in its checkout. |
| `cw design` | Draft or revise a design, or reopen its pending review, when the selected slice allows it. |
| `cw refine <change>` | Improve an open slice from its verified baseline and verify the resulting source again. |
| `cw walkthrough <target>` | Explain actual source. Try `cw walkthrough TransactionProcessor#process` or `cw walkthrough staged diff`. |
| `cw learn <feedback>` | Propose an exact Personal Policy change based on reusable feedback. |
| `cw policy [design\|implementation\|walkthrough]` | Show Personal Policy configuration and optional phase rules. |
| `cw init` | Create missing Personal Policy starter files in the active directory. |
| `cw help` | Show the command list. |

See the [interaction guide](skill/references/interaction.md) for bundled Ruby CLI usage.

## Personal Comprehension Policy

Personal Comprehension Policy stores reusable preferences in optional Markdown files.

| Policy file | Stage | Purpose |
| --- | --- | --- |
| `policies/design.md` | Design | Preferred structure, level of detail, terminology, and presentation of designs. |
| `policies/implementation.md` | Implementation | Language-independent preferences for readable code and clear behavior. |
| `policies/ruby.md` (or another language policy) | Implementation | Coding conventions and readability preferences for a specific language. |
| `policies/walkthrough.md` | Walkthrough | Preferred explanation order, depth, examples, and execution traces. |

Ask for `cw init` to create starter files in `~/.config/comprehension-workflow/`. The command preserves your existing files. Later sessions on the same host find the directory automatically. Use `cw policy` to check the active directory or `cw policy design` to read Design rules.

Set `CW_PERSONAL_POLICY_DIR` in the agent's command environment to use a different directory. It takes precedence over the default. Without a Personal Policy, the workflow uses the built-in standards. Try `cw learn from the design feedback above` when you want the agent to propose a reusable rule. The policy changes after you explicitly accept the exact edit.

See the [policy guide](skill/references/personal-comprehension-policy.md) and [starter examples](examples/personal-comprehension-policy/README.md).

## On-Demand Walkthrough

In Codex, use `$cw walkthrough <target>` for a Workflow slice or an existing project. Walkthrough is read-only by default.

```text
$cw walkthrough PaymentProcessor#process
$cw walkthrough staged diff
```

See the [Walkthrough guide](skill/references/walkthrough.md) for supported targets.

## Development

Install the current checkout, including local changes, into a separate project for testing.

```bash
bin/dev-install ~/Sources/example-project
cat ~/Sources/example-project/.agents/skills/cw-dev/DEV-BUILD
bin/dev-uninstall ~/Sources/example-project
```

Run `bin/dev-install` again to update the managed copy. It validates the new bundle before replacing the previous one. Use `DEV-BUILD` to check the source commit, branch, working tree status, and content digest. The runtime reports the public CW version.

Start a fresh session in the target project and select `$cw-dev` in Codex or `@cw-dev` in OpenCode. Both discover the project-local `.agents/skills/cw-dev` alongside user-wide `cw`. Other agents may use different Skill directories.

To rebuild and check the public package, use the release commands below.

```bash
ruby bin/release --build
ruby bin/release --check
```

Workflow records live under `.comprehension-workflow/` in the target project. Review them before sharing.

## Feedback

Share feedback in [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues). Include the agent, environment, and a reproducible example when helpful.
