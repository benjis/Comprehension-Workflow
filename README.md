# Comprehension Workflow

**Build at AI speed. Understand before you sign off.**

*A comprehension-first implementation workflow for AI coding agents.*

**English** · [简体中文](README.zh-CN.md)

AI coding agents can generate software faster than ever. Our ability to understand that software hasn't accelerated at the same rate. **Comprehension Workflow is built for the part of AI-assisted development that doesn't scale automatically: human understanding.**

It helps you understand and approve what will be built, keeps implementation accountable to that design, and provides source-grounded explanations of what was actually created. Most of the process is automated. **You focus on two moments: before implementation and after verification.**

## The bottleneck has moved

AI agents can implement features, write tests, refactor modules, and carry out increasingly complex tasks with little intervention. Code generation is becoming faster and cheaper. But generating a thousand lines of code in minutes doesn't mean an engineer can understand their behavior, assumptions, and consequences in minutes.

That gap matters in production. When an AI-generated change corrupts data, disrupts a business process, or introduces a security vulnerability, developers still have to investigate, maintain, and take responsibility for the software. An engineer cannot meaningfully sign off just because an agent says the task is done and the tests are green. **Engineering sign-off is not a rubber stamp. It requires understanding.**

Longer-running, more capable agents are a genuine advance, not something we want to discourage. Yet more generation throughput doesn't increase human comprehension bandwidth. As agents make more decisions between review points, it becomes harder to reconstruct how the final implementation came to be.

### Vibe coding isn't the same as engineering comprehension

Vibe coding can be excellent for prototypes, experiments, and situations where limited knowledge of the internals is an acceptable trade-off. But when you must maintain a system, diagnose failures, or answer for production behavior, accepting generated code without understanding its important decisions isn't enough. Comprehension Workflow isn't anti-agent or anti-autonomy; it starts with a different requirement: **the person responsible for the software needs to understand what they're signing off on.**

Asking the agent to explain everything afterward helps, but it's not a complete answer. A retrospective explanation may overlook decisions or reconstruct a plausible story instead of accurately describing what was built. A huge reasoning transcript isn't a human mental model either. Understanding needs a design you approved, evidence gathered against real source code, and an independent check of the result.

**Most AI coding workflows optimize getting work done. Comprehension Workflow optimizes understanding the work that gets done.**

## Two moments need your attention

You choose the scope of work. The agent manages the normal implementation path, and you participate primarily at two human touchpoints.

| Your moment | What you do | What the agent handles |
| --- | --- | --- |
| **1. Design Review — before implementation** | Understand the proposal, ask questions, approve or reject, and select how deeply you want each important part explained later. | Structure the design, behavioral pseudocode and rationale; recommend focus levels; preserve your decision. |
| **2. Completion Walkthrough — after verification** | Read explanations beside real code and evidence, and decide whether you understand the result well enough to sign off. | Extract requirements, prepare acceptance tests, implement, capture knowledge, verify, and assemble the walkthrough. |

A design defect may send the work back for another approval, and unresolved issues may need your intervention. These are safeguards rather than routine checkpoints for every phase.

```mermaid
flowchart TD
    A["You choose a comprehensible Implementation Slice"]
    B["Agent prepares Design Draft + Behavioral Pseudocode"]
    C{"1. Human Design Review"}
    D["Automatic Requirements Extraction"]
    E["Acceptance Test Preparation"]
    F["Implementation + Incremental Capture"]
    G["Independent Verification"]
    H{"Verification result"}
    I["2. Code-Aligned Completion Walkthrough"]
    A --> B --> C
    C -->|Approve| D
    C -->|Clarify| C
    C -->|Reject| B
    D --> E --> F --> G --> H
    H -->|Conformant| I
    H -->|Repair needed| F
    H -->|Design defect| B
```

### See the two human touchpoints

**Design Review:** Review structured behavioral pseudocode, examine design rationale, choose *Walkthrough / Summary / Agent-managed* focus, and approve, clarify, or reject.

<!-- SCREENSHOT SLOT: Replace the following placeholder with:
![Comprehension Workflow Design Review showing behavioral pseudocode and focus selection](docs/images/design-review-en.png)
-->

> **Screenshot placeholder — Design Review (English).** Add `docs/images/design-review-en.png` here.

**Completion Walkthrough:** Explore the approved design alongside actual code, implementation explanations, significant discoveries when present, and verification evidence.

<!-- SCREENSHOT SLOT: Replace the following placeholder with:
![Comprehension Workflow code-aligned Completion Walkthrough](docs/images/completion-walkthrough-en.png)
-->

> **Screenshot placeholder — Completion Walkthrough (English).** Add `docs/images/completion-walkthrough-en.png` here.

## What changes compared with conventional AI coding?

| Common AI coding approach | Comprehension Workflow |
| --- | --- |
| Describe a task and inspect the final result. | Choose a comprehensible slice and approve its design before implementation. |
| Review a plan or high-level spec. | Read **Structured Behavioral Pseudocode** showing principal execution paths and decisions. |
| Decide what to investigate when the diff arrives. | Select your comprehension focus before code is written. |
| Let implementation and testing evolve together. | Derive behavioral requirements and prepare acceptance tests from the Approved Design first. |
| Ask for an explanation after the code is finished. | Capture explanation material during implementation, tied to actual source content. |
| Treat passing tests as a broad completion signal. | Independently assess design conformance and evidence for specific targets. |
| Receive a change summary. | Receive a code-aligned walkthrough tailored to what you wanted to understand. |

The difference isn't more paperwork. **Developer understanding is an intended deliverable of the implementation process.**

## Fits into your existing workflow

You don't need to replace your brainstorming, requirements-discovery, specification, or project-planning tools. Use them to explore a feature, challenge assumptions, and break the work into tickets. Then give a coherent, human-comprehensible ticket to Comprehension Workflow as an **Implementation Slice**.

```text
Brainstorming / Requirements Discovery
                  |
                  v
        Feature Specification
                  |
                  v
         Implementation Tickets
                  |
             Select one
                  |
                  v
        Comprehension Workflow
         Design -> Implement
         Verify -> Understand
```

You can also begin directly with a well-scoped task. Comprehension Workflow develops the slice-level design and implementation contract; it doesn't try to replace upstream product discovery or dictate how your project should be planned.

## What happens inside?

### 1. You choose an Implementation Slice

An Implementation Slice is a coherent piece of work whose important behavior and design decisions you can reasonably understand. It can span several components; it doesn't need to fit into one function or an arbitrary line count. The agent may suggest boundaries, but **you decide how much new understanding to take on at once.**

### 2. The agent designs; you review

The agent prepares a Design Draft describing the purpose, concepts, responsibilities, relevant data contracts, important rationale, and critical invariants. Its centerpiece is **Structured Behavioral Pseudocode**: human-readable execution logic showing interfaces, conditions, state changes, and failure paths before production code exists. It is more specific than “implement retries” yet doesn't prescribe every private method.

Logical Blocks and linked Design Rationales make the design reviewable. In the browser you assign a focus level to important parts: **Walkthrough** for depth, **Summary** for the essentials, or **Agent-managed** where detailed explanation isn't needed. You then **Approve** the exact design, request **Clarification** while it remains pending, or **Reject with Reason** so it can be revised.

### 3. Requirements and acceptance tests are prepared automatically

Once you approve the design, the agent derives behavioral requirements and prepares acceptance tests **before implementation**. This is acceptance-first rather than unit-test-first for every internal method: the tests represent the observable behavior agreed in the design, not a convenient description of code already written. No extra routine human approval is needed here.

### 4. Implementation captures knowledge as it happens

The agent implements against the Approved Design and incrementally captures source locations, explanations, examples, and links to rationale. Captures refer to actual source content, not just remembered steps; when code changes, stale mappings can be detected and reconciled. **The goal is to explain the code that exists, not the code the agent remembers building.**

If implementation reveals an important technical choice compatible with the Approved Design, the workflow can register an `IMPL-*` discovery for explanation and verification. If a discovery changes the approved behavioral contract, it must go back to Design for human approval. Neither routine details nor imaginary discoveries need to be recorded.

### 5. Independent Verification checks the result

An independent verification step compares the actual implementation with the Approved Design, requirements, acceptance tests, and source-bound evidence. It may return **Conformant** (proceed), **Repair Needed** (fix and verify again), **Design Defect** (return for human-reviewed design revision), or **Unresolved** (seek human resolution).

Verification also distinguishes **Directly Tested**, **Verified Another Way**, and **Uncovered** for relevant comprehension targets. A passing suite does not automatically prove a particular behavior was tested.

### 6. Completion gives you a code-aligned walkthrough

The final browser walkthrough follows the focus you selected earlier. For each important part, it connects **Approved Pseudocode → Actual Code → Design Rationale → Implementation Explanation → Verification Evidence**. Compatible implementation discoveries appear when applicable. Missing, stale, or unverified explanations are identified as gaps rather than presented as established facts.

**Functional Conformance** and **Comprehension Delivery** are reported separately. Even a conformant implementation doesn't prove that a person has understood it. The workflow gives you material for an informed judgment; the human sign-off remains yours.

## Getting started

**Version 0.2.0 · Release validation in progress**

Prerequisites: Ruby 3.3, Bundler, and a coding agent environment compatible with the installed Skill.

From the Comprehension Workflow source repository:

```bash
bundle install
ruby bin/release
```

Start a new coding agent session so it can discover the installed Skill, then give it an Implementation Slice. For example:

> Use Comprehension Workflow to implement an idempotent refund operation. Before approving the design, I want to understand the concurrency and data-consistency decisions.

The agent guides the normal workflow and presents the human review moments. The core features have passed automated tests; **installed end-to-end validation, including Browser Review lifecycle and agent continuation, remains a release check**.

## Deliberately focused

Comprehension Workflow doesn't automatically choose your feature scope, require line-by-line explanations, replace upstream discovery tools, or promise bug-free AI code. It uses a local Ruby Controller and Agent Skills, with workflow artifacts persisted under `.comprehension-workflow/` and Git-ignored by default. Its core design aims to remain independent of any single coding-agent vendor.

**It's not designed to slow AI down. It's designed to keep human understanding from falling behind.**

---

*Code generation is becoming abundant. Human understanding remains a responsibility.*
