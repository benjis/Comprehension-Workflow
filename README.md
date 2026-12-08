# Comprehension Workflow

[**English**](README.md) · [简体中文](README.zh-CN.md)

**Make AI-generated code easier to understand, review, and maintain.**

Comprehension Workflow is an AI-assisted software development workflow centered on developer comprehension. It connects human-reviewed design, test-driven implementation, independent verification, code refinement, and on-demand source walkthroughs. An optional **Personal Comprehension Policy** records your design, coding, and explanation preferences so future results can better match your working style.

The goal is simple: **retain meaningful engineering control without having to supervise every line of AI-generated code.**

## How it works

```mermaid
flowchart TD
    A[Choose an implementation slice] --> B[Design Draft]
    B --> C{Design Review}
    C -->|Clarify or revise| B
    C -->|Approve| D[Behavioral requirements and acceptance tests]
    C -.-> P[Optional design policy improvement]
    D --> E[Implementation with test-first development]
    E --> F[Independent verification]
    F -->|Issues found| E
    F -->|Verified| G{Developer chooses}
    G -->|Review or explain| H[Source walkthrough]
    H --> G
    G -->|Refine| I[Improve code and tests]
    I --> F
    G -->|Finish| J([Complete])
```

### 1. Review the design

Start with an **Implementation Slice**: a coherent set of behaviors small enough to reason about together.

The agent prepares a **Design Draft** with **Structured Behavioral Pseudocode**, important component responsibilities, method contracts, data shapes, outcomes, invariants, and design rationale. A small change gets a small design; consequential behavior receives enough detail for an informed decision.

In the Design Review browser, annotate specific parts of the draft as you read. Choose **Submit Feedback** to ask for clarification or request changes, **Reject with Reason** to revisit the approach, or **Approve Design** to accept the exact version shown. The **Approved Design** becomes the behavioral contract for implementation and verification.

### 2. Implement with tests

The agent extracts traceable behavioral requirements and prepares **Acceptance Tests** before implementing the corresponding behavior. Implementation follows **RED → GREEN → REFACTOR** for new testable behavior:

- **Acceptance Tests** check externally observable behavior against the approved contract.
- **Unit Tests** check independently testable component behavior, written test-first where meaningful.

The implementation follows the approved design, project engineering conventions, and any configured personal readability preferences.

### 3. Independently verify

An independent agent or verification context reviews the actual source, behavioral requirements, tests, and supporting evidence against the Approved Design. Findings are addressed and verified again. Changes to the agreed behavioral contract return for design review.

Verification is tied to the source being checked, so results from an earlier code version are not treated as evidence for a later one.

### 4. Review, refine, or finish

After verification, inspect the checked source or Git diff. You can:

- **Review / Explain** — explore how the implementation works and ask follow-up questions.
- **Refine** — request clearer names, simpler flow, or other behavior-preserving improvements. Updated source goes through verification again.
- **Finish** — complete the implementation slice.

When your feedback reveals a reusable coding preference, the agent can propose adding it to your Personal Comprehension Policy for future tasks.

## Personal Comprehension Policy

**Personal Comprehension Policy** is an optional collection of developer-managed Markdown files that records reusable preferences for design, implementation, and code explanations.

| Policy file | Stage | Purpose |
| --- | --- | --- |
| `policies/design.md` | Design | Preferred structure, level of detail, terminology, and presentation of designs. |
| `policies/implementation.md` | Implementation | Language-independent preferences for readable code and clear behavior. |
| `policies/ruby.md` (or another language policy) | Implementation | Coding conventions and readability preferences for a specific language. |
| `policies/walkthrough.md` | Walkthrough | Preferred explanation order, depth, examples, and execution traces. |

The agent loads relevant policies for each stage. Feedback from design review, code refinement, or a walkthrough can lead to a proposed **Add, Clarify, Replace, Consolidate, or Retire** change. Only an update you explicitly authorize is saved. Subsequent designs, implementations, and walkthroughs can use the updated preferences.

Because the policies are plain Markdown, they are portable across compatible agent environments. Different models and agents may interpret the same guidance differently.

Personal preferences customize presentation and code style while preserving the project's behavioral, testing, and verification requirements.

See the [Personal Policy starter](examples/personal-comprehension-policy/README.md) and [policy guide](.agents/skills/comprehension-workflow/references/personal-comprehension-policy.md).

## On-demand code walkthroughs

The standalone [`comprehension-walkthrough`](.agents/skills/comprehension-walkthrough/SKILL.md) Skill works in an existing codebase, independently of the implementation workflow.

Ask it to explain a **file, method, selected code, Git commit, Git diff, or Implementation Slice**. It reads the relevant source and builds a useful mental model using responsibilities, method contracts, data shapes, execution paths, and concrete examples. You can ask follow-up questions and adjust the level of detail naturally.

Walkthroughs inspect code by default. When you want to change the implementation, request a separate refinement or editing action.

Example prompts:

> Walk me through `TransactionProcessor#retry_pending_transactions`. Show how balances and the pending queue change after each transaction.

> Explain my staged Git diff, focusing on behavior changes and state transitions.

> Explain this Ruby expression with a small input/output example.

## Getting started

### Requirements

- Node.js 22.20 or later
- Git
- Ruby 3.3
- A coding agent that can run local commands in your project

### Install

From your project directory, install the implementation workflow:

```bash
npx skills add benjis/Comprehension-Workflow --skill comprehension-workflow
```

Install the standalone code walkthrough:

```bash
npx skills add benjis/Comprehension-Workflow --skill comprehension-walkthrough
```

You can install either Skill or both. Use the Skills CLI's `--global` or `--agent` options to select the installation scope and coding agent. Start a fresh agent session after installation.

### Use the implementation workflow

Ask your agent:

> Use Comprehension Workflow to implement idempotent refunds. Show me the main components, result states, and concurrent retry behavior before I approve the design.

### Use personal preferences

Create your own policy directory using the [starter package](examples/personal-comprehension-policy/README.md), then expose it to your agent's command environment:

```bash
export CW_PERSONAL_POLICY_DIR=/absolute/path/to/my-comprehension-policy
```

The workflow also works with its built-in standards when you do not configure a personal policy.

### Development

Build or check the distributed Skills from a repository checkout:

```bash
ruby bin/release --build
ruby bin/release --check
```

Project-local workflow records are stored under `.comprehension-workflow/`; review their contents before sharing or committing them.

## Feedback

Issues, ideas, and examples of what works or creates comprehension friction are welcome in [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues). Include your coding agent, environment, and a reproducible example when possible. Avoid sharing private source code or sensitive project artifacts.

---

**Understand the design. Verify the behavior. Make the code easier to work with.**
