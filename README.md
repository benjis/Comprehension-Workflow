# Comprehension Workflow

[**English**](README.md) · [简体中文](README.zh-CN.md)

**Keep AI-generated code within human understanding.**

*A developer-first implementation workflow built around understanding AI-written code.*

AI coding agents can produce substantial amounts of code in minutes. The engineers responsible for reviewing, shipping, and maintaining that code cannot develop an understanding of it at the same speed.

As code generation accelerates, an important question becomes harder to ignore:

**How do we make sure we understand the code we're approving, reviewing, and ultimately responsible for?**

Comprehension Workflow makes understanding part of the implementation process:

- **Before coding**, review a concrete description of the behavior the agent intends to implement.
- **During coding**, capture explanations and important decisions as the implementation takes shape, with references to the actual source code.
- **After verification**, follow a code-aligned walkthrough from the approved design to the finished implementation, then decide whether you're ready to sign off.

The goal isn't to make AI write code faster. It's to help human understanding keep pace with AI-generated code.

## Contents

- [Why another workflow?](#why-another-workflow)
- [How is it different from typical AI coding?](#how-is-it-different-from-typical-ai-coding)
- [The workflow at a glance](#the-workflow-at-a-glance)
- [Phase 1: Choose an Implementation Slice](#phase-1-choose-an-implementation-slice)
- [Phase 2: Review and approve the design](#phase-2-review-and-approve-the-design)
- [Phase 3: Extract requirements and prepare acceptance tests](#phase-3-extract-requirements-and-prepare-acceptance-tests)
- [Phase 4: Implement and capture understanding](#phase-4-implement-and-capture-understanding)
- [Phase 5: Independently verify the implementation](#phase-5-independently-verify-the-implementation)
- [Phase 6: Walk through the code and sign off](#phase-6-walk-through-the-code-and-sign-off)
- [How it fits into your development process](#how-it-fits-into-your-development-process)
- [Quick start](#quick-start)
- [Feedback and support](#feedback-and-support)

## Why another workflow?

Modern AI coding agents can plan, implement, test, refactor, and work through increasingly complex development tasks on their own. That's a major improvement in productivity, but it doesn't eliminate a fundamental constraint:

**Code generation can keep getting faster. Human comprehension has limits.**

An agent might generate a thousand lines of code in a few minutes. Understanding the behavior, assumptions, trade-offs, and failure paths behind those lines still takes real engineering effort.

For prototypes and exploratory work, getting something running quickly may be all you need. Vibe Coding has made it remarkably easy to turn an idea into a working experiment.

Production software is different. Once code handles real business rules, customer data, or operational responsibilities, someone needs to be able to maintain it, investigate failures, and make changes safely. That requires more than knowing what the code does. It means understanding why it was designed that way and how it behaves under different conditions.

A typical AI-generated completion summary might list changed files, completed tasks, and passing tests. Useful information, certainly. But a summary isn't the same as understanding, and passing tests don't replace an engineer's judgment.

Asking an agent to explain the code afterward can help, too. The problem is that it may have to reconstruct the reasoning behind the implementation from the finished code.

**Engineering sign-off shouldn't mean approving code you haven't had a meaningful opportunity to understand.**

Developers should be able to examine the important behavior before implementation and trace that behavior through the actual source code before accepting the result.

That's the idea behind Comprehension Workflow: **understanding is a deliverable, not an afterthought.**

## How is it different from typical AI coding?

Other coding agents can plan, write tests, and explain code. Comprehension Workflow isn't built around the claim that they can't.

The difference is **when understanding is developed, how it stays connected to the implementation, and what the developer receives at the end.**

| Typical AI coding experience | Comprehension Workflow |
| --- | --- |
| Describe a task, approve a high-level plan, and leave many implementation decisions to the agent. | **Review concrete behavior before coding**, using structured behavioral pseudocode to examine branches, state changes, and failure paths. |
| The agent finishes quickly, leaving the developer to make sense of a potentially large diff. | Identify what matters during design review, then **capture source-aligned explanations during implementation**. |
| Ask for a code explanation after implementation, potentially reconstructing decisions from the finished result. | Preserve significant implementation decisions and connect explanations to source code, checking whether those explanations have become stale. |
| Receive a list of changes, test results, and a completion summary. | Independently review design conformance and supporting evidence, then deliver a **walkthrough tied to the actual code**. |
| The agent finishes the task, and the interaction ends. | Ask questions, raise concerns, or explicitly confirm your understanding through a recorded human sign-off. |

The distinction starts with design.

**Approving what an agent plans to build is not quite the same as understanding how the important behavior will work.**

Structured Behavioral Pseudocode provides a behavioral contract for the implementation. It isn't meant to predict every line of production code or eliminate implementation freedom. Instead, it describes the decisions, paths, and constraints that the implementation must preserve.

If an important part of that contract needs to change, the agent brings the design back for review rather than silently changing the agreement.

The same principle applies at completion. Instead of stopping at "here's what I changed," Comprehension Workflow helps you start with what you approved and find how it was implemented in the actual code.

## The workflow at a glance

Comprehension Workflow has two primary human review points: **Design Review** and **Completion Review**.

But the value doesn't come from adding two approval buttons to an otherwise autonomous process. It comes from the work between those reviews: extracting behavioral requirements, preparing acceptance tests, capturing source-aligned explanations, reconciling those explanations with the final code, and independently checking the result.

```mermaid
flowchart TB
    A([Developer chooses an Implementation Slice])
    B[Prepare design and behavioral pseudocode]
    C[Human Design Review]
    D[Extract behavioral requirements and invariants]
    E[Define acceptance criteria and prepare tests]
    F[Implement code and capture explanations]
    G[Reconcile explanations with final source]
    H[Independently verify design conformance and evidence]
    I[Deliver code-aligned walkthrough]
    J[Human Completion Review]
    Z([Confirm understanding and record sign-off])

    A --> B --> C
    C -->|Approved| D
    D --> E --> F --> G --> H
    H -->|Conformant| I
    I --> J
    J -->|Understood| Z
```

**The workflow begins with the amount of change you choose to understand and ends with your decision to sign off on that understanding.**

The diagram shows the normal path. Design questions or rejection lead to another design revision. Implementation problems lead to repair and re-verification. A design defect returns to Design Review. If something remains unclear at Completion Review, sign-off can stay pending.

Under normal conditions, the developer participates primarily at the two review points. The agent drives the intermediate stages, but those stages are not an opaque black box.

Here's what each phase contributes.

## Phase 1: Choose an Implementation Slice

Work begins with an **Implementation Slice**: a related set of behaviors you want the agent to implement.

A slice might involve one component or several cooperating modules. Its size isn't determined by a fixed number of files, methods, or lines of code.

The more useful question is:

**Can you reasonably understand the behavior and important design decisions in one review?**

If a slice is too large, it's easy to overlook important details or approve something you don't fully understand. If it's too small, the review overhead may outweigh the value.

The agent can help define the boundary, but you decide how much new behavior and complexity you're prepared to take on.

Instead of treating larger and longer autonomous tasks as an end in themselves, Comprehension Workflow organizes implementation around changes a human can reasonably comprehend.

## Phase 2: Review and approve the design

Before writing production code, the agent prepares a **Design Draft**.

The design describes the goal, proposed approach, key concepts, responsibilities, decisions, and constraints. At its center is **Structured Behavioral Pseudocode**.

**Logical Blocks** describe important operations, conditional branches, state transitions, and failure paths. **Design Rationales** explain the reasoning behind significant choices.

Consider a simple requirement:

> Implement idempotent refunds so the same request isn't processed twice.

That's a useful goal, but it leaves much of the actual behavior open to interpretation.

A more concrete design needs to explain how duplicate requests are identified, what happens when two requests arrive concurrently, when the first result is persisted, what a retry receives, and how failures are handled.

Those details matter to the implementation, and they should be understandable before the code is written.

### Choose what deserves your attention

Not every part of an implementation needs the same level of explanation.

During Design Review, you can choose a **Comprehension Focus** for individual Logical Blocks and Design Rationales:

| Focus | What you'll receive |
| --- | --- |
| **Walkthrough** | A detailed explanation of important execution paths and design decisions, connected to the actual source code. |
| **Summary** | A concise explanation of the core behavior and key trade-offs. |
| **None** | No additional explanation is requested for that part. Approved behavior must still be implemented and verified. |

This lets you spend more attention on unfamiliar, complex, or important areas without having to study every implementation detail equally.

### Human Design Review

You have three ways to respond:

- **Approve** — Accept the current design and allow implementation to proceed.
- **Clarification Required** — Ask a question. The design remains pending until you explicitly approve it.
- **Reject with Reason** — Request changes and review a revised design.

A clarification isn't treated as approval, and rejection never means implicit consent.

Only the exact design version you approve becomes the basis for subsequent requirements, implementation, and verification.

![Design Review showing pseudocode, Focus selectors, and the decision form](images/design-review-en.png)

## Phase 3: Extract requirements and prepare acceptance tests

Once the design is approved, the agent extracts **Behavioral Requirements** from the full approved design.

These cover observable inputs and outputs, conditional behavior, error handling, state changes, and **Invariants** that must hold. Each requirement is linked back to its location in the design so it can be traced during verification.

Next, the agent defines **Acceptance Criteria** and prepares **Acceptance Tests** using the target project's own testing tools and conventions.

If a behavior cannot be covered by an executable test, the workflow calls for that limitation to be recorded along with an alternative verification approach.

This is closer to **Acceptance Test–Driven Development (ATDD)** than conventional unit-test-focused TDD: establish what successful behavior looks like before implementing it.

Comprehension Workflow doesn't require tests for every internal method, prescribe a particular test framework, or depend on Cucumber-style specifications.

**The point isn't to maximize the number of tests. It's to make sure the important behaviors and constraints in the approved design have a way to be checked.**

By turning the approved design into traceable acceptance expectations before implementation, the workflow helps reduce the risk of quietly dropping important behavior along the way.

## Phase 4: Implement and capture understanding

This is one of the central ideas behind Comprehension Workflow:

**Don't wait until the code is finished to start building an understanding of it.**

As the agent implements the approved behavior, the workflow instructs it to save **Incremental Comprehension Captures** for the areas you've chosen to focus on.

Depending on the target, these records can include:

- Relevant source files and code ranges.
- How an important part of the behavior is implemented.
- How the implementation relates to the approved design.
- Explanations of branches, state changes, and failure handling.
- Examples that make the behavior easier to follow.
- Significant technical decisions discovered during implementation.

Those new decisions can be recorded as **Implementation Discoveries**.

A discovery that fits within the approved behavioral contract can be captured without restarting design review. If it changes that contract, the design needs to be reviewed and approved again.

### Why capture explanations during implementation?

The final code can show you how something works, but it doesn't necessarily preserve the reasoning behind every important decision.

Recording explanations and source references as implementation progresses gives the eventual walkthrough more to work with than the finished code alone.

The records are also associated with the source they describe. During resume, progress checks, and finalization, the workflow can detect when mapped files have changed and an explanation may be stale. The agent then needs to revisit the affected code and update the record.

This isn't real-time monitoring of every file edit, and the quality and timing of the captures still depend on the agent following the workflow instructions. But it creates a traceable connection between the approved design, implementation decisions, explanations, and source code.

**The final walkthrough draws on understanding captured during implementation, rather than relying entirely on a retrospective explanation of the finished code.**

## Phase 5: Independently verify the implementation

When the implementation is ready, the workflow calls for an **independent verifier**: a separate agent or fresh verification session, rather than relying solely on the implementation agent's own assessment.

The verifier examines the approved design, extracted requirements, acceptance test plan, actual source code, and relevant evidence. It then performs fresh checks against the implementation.

Verification focuses on two related questions.

**Design Conformance:** Does the implementation follow the approved behavioral contract? Are the important branches, state changes, invariants, and failure paths represented? Has any significant behavior drifted from what was approved?

**Behavioral Coverage:** What evidence supports each important behavior? What do the tests actually check? Are there gaps or claims that cannot yet be verified?

For recorded comprehension targets, coverage can be reported as:

- **Directly tested** — Supported by a corresponding passing test case.
- **Verified another way** — Supported by other recorded checks and evidence.
- **Uncovered** — Sufficient verification evidence is not available.

A passing test suite does not automatically establish that every important behavior has been tested. The verifier also needs to judge whether the evidence supports the claimed behavior.

### What independent verification can—and cannot—establish

**Independent verification does not guarantee correctness.**

Even a conformant result cannot prove that requirement extraction was exhaustive, that every possible input is handled correctly, or that the software contains no defects.

Its purpose is to examine the implementation against the approved design from a relatively independent perspective, looking for omissions, design drift, and unsupported conclusions.

Independence doesn't mean reviewing the code without context. The verifier needs the design, implementation, and evidence to do meaningful work. What it should not do is simply inherit the implementation agent's unverified reasoning as fact.

If verification identifies an implementation problem, the workflow returns to repair and verification. If it finds a defect in the approved design, the work returns to Design Review. Unresolved issues may require human input.

**Passing functional verification and successfully delivering an explanation the developer can understand are separate outcomes.**

## Phase 6: Walk through the code and sign off

After functional verification, the agent normally opens a **Completion Walkthrough** in the browser when usable walkthrough material is available. A static HTML version can also be generated for offline reading.

This isn't simply a list of modified files, completed tasks, and test results.

**You can start with the behavioral pseudocode you approved before coding, find where that behavior appears in the real implementation, and follow the relevant execution paths through the source.**

The design rationales, explanations captured during implementation, and verification evidence help clarify why the code was written that way and how it relates to the original agreement.

Your Comprehension Focus determines which areas receive a detailed walkthrough and which receive a shorter explanation. Missing, stale, or unverified explanations are shown as gaps rather than treated as successful comprehension delivery.

The two human reviews now connect:

**At Design Review, you understand the behavior the agent intends to build. At Completion Review, you see how that behavior was implemented in actual code.**

### The final decision is yours

Completion Review gives you three ways to respond:

- **Sign Off** — Confirm that you understand the implementation and record your acknowledgement.
- **Clarification Required** — Ask a question and continue the review after the agent responds.
- **Not Ready to Sign Off** — Record unresolved concerns or missing material without approving your understanding.

Questions and concerns are not silently converted into sign-off.

The workflow keeps **Functional Conformance**, **Comprehension Delivery**, and **Human Comprehension Sign-off** as distinct records.

Passing tests doesn't mean you understand the code. And signing off on your understanding doesn't mean the code is guaranteed to be defect-free.

![Completion Walkthrough showing annotated Ruby source, coverage, and human sign-off](images/completion-review-en.png)

### Pick up where you left off

A human review may last longer than a single agent turn.

If the agent has ended its turn while you're still reviewing in the browser, you can submit your decision and then return to the agent conversation with:

`Resume Comprehension Workflow`

The agent can inspect the saved review state and continue processing your feedback. If the local review server has stopped, it can use the persisted records to recover and reopen a pending review.

**Your understanding and sign-off shouldn't depend on keeping a single agent conversation running indefinitely.**

## How it fits into your development process

Comprehension Workflow doesn't ask you to abandon your existing brainstorming, requirements analysis, planning, or specification-driven development tools.

Those approaches help establish **what needs to be built**. Once you have a reasonably defined task, you can choose an Implementation Slice and use Comprehension Workflow to carry it through behavioral design, implementation, verification, and comprehension delivery.

You can also start directly with a small, clearly scoped task. There's no requirement to build an elaborate specification system first.

Comprehension Workflow isn't trying to own the entire software development lifecycle. It focuses on one question:

**When AI finishes implementing a change, does the developer have enough concrete, source-aligned information to genuinely understand what changed?**

The workflow is language- and framework-agnostic with respect to the target project. Acceptance tests and implementation follow the project's existing conventions, while comprehension and verification are organized around the approved behavioral contract.

## Quick start

Comprehension Workflow can be used with projects written in different languages and frameworks. Its current controller requires **Ruby 3.3 and Bundler** to run.

You'll also need Git, a browser, and a coding agent that can execute local commands and access the target project.

The browser must be able to reach the controller's local review URL. Running the agent and browser on the same machine is the simplest setup.

Clone the repository and check its version:

```bash
git clone https://github.com/benjis/Comprehension-Workflow.git
cd Comprehension-Workflow
ruby bin/release --version
```

These installation instructions target **0.3.0**. Make sure the checkout reports `0.3.0` before continuing:

```bash
bundle install
ruby bin/release
ruby "$HOME/.agents/skills/comprehension-workflow/.release/bin/comprehension-artifacts" --version
```

By default, the Skill and controller are installed to:

`~/.agents/skills/comprehension-workflow`

The final command should report `0.3.0`.

Once installed, start a new coding agent session in the project you actually want to work on, outside the Comprehension Workflow source checkout.

For example:

> Use the Comprehension Workflow skill to implement idempotent refunds. Before I approve the design, help me understand how concurrent retries preserve the result of the first request.

If your agent doesn't discover the Skill automatically, point it to the installed `SKILL.md`. If the browser doesn't open, use the local review URL printed by the controller.

### Upgrade, roll back, or uninstall

To upgrade or roll back, run the installer from the checkout of the version you want.

The installer backs up recognized existing installations and reports their locations. It won't silently overwrite an unrecognized directory with the same name. You can inspect that directory first or use `--agent-home` to select a separate installation location.

To uninstall, move the installed Skill directory outside your agent's discovery paths.

Workflow records created under `.comprehension-workflow/` in your target project should remain local and be excluded from Git. These records can contain implementation details that you may not want to commit or share.

## Feedback and support

Feedback, bug reports, and suggestions are welcome through [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues).

When reporting a problem, please include the Workflow version, coding agent, operating system, and the stage where the issue occurred. Avoid posting private source code, sensitive data, or internal workflow records in public issues.

**If your development team is interested in adopting Comprehension Workflow or needs help with setup, integration, or day-to-day use, feel free to get in touch.**

---

**Comprehension Workflow doesn't replace engineering judgment. It helps engineers understand the code they're being asked to approve and take responsibility for.**