# Implementation Slice Design & Structured Behavioral Pseudocode

## Writing Style

Write for an experienced developer reading the design for the first time. Use plain, natural language that sounds like one engineer explaining a design to another. Choose the working language using the [workflow's language guidance](../../comprehension-workflow/references/implementation-workflow.md#language).

- Use short, direct sentences. Say who does what, under which conditions, and what happens next.
- Describe concrete behavior before introducing a technical term. Explain unfamiliar mechanisms in everyday language.
- Keep familiar technical terms and follow the project's terminology. Use a second-language label when it helps the reader identify the term.
- Use Behavior-Oriented Natural Language for behavioral pseudocode. Use structured control flow where it helps readers follow the behavior.
- Give consequential ideas enough room to be understood. Split a dense sentence when two simpler sentences are easier to read.
- Keep a professional, conversational tone.

### Examples

> Two processes may try to save at the same time. Only one can succeed. The other must leave the saved record intact.

> When the first save succeeds, the returned ID must match the ID in the file.

> If a file already exists, keep its bytes intact whether the ID matches, the ID differs, or the file is damaged.

These examples illustrate the writing style. Use examples from the slice under review when writing a design.

### Review the Writing

Before presenting the design, check the writing separately from technical correctness. Read it as a developer who is new to the proposed design. Simplify awkward phrasing, make implicit actions explicit, and preserve technical meaning. Aim for understanding on the first reading.

## 1. Primary Objective: Human Comprehension First

The primary objective of the Implementation Slice Design stage is to help the human developer **build an accurate mental model of the proposed implementation as quickly and effortlessly as possible**.

The design must clearly communicate:

- **What** problem the slice solves.
- **Which** new concepts, responsibilities, and data structures are introduced.
- **Why** significant design decisions are made.
- **How** the proposed components interact and behave.
- **What** the implementation must preserve.

Optimize for **Mental Model Fidelity**: the system ultimately implemented should closely resemble the design understood and approved by the human, at the agreed level of abstraction.

Do not optimize primarily for token efficiency, minimum document length, or exhaustive implementation detail.

**Compress the obvious. Expand the surprising, consequential, or difficult.**

The reader should understand the design without needing to inspect production source code.

### 1.1 Minimum Sufficient, Comprehensible Design

Apply **KISS** and **YAGNI** to the architecture, while keeping the design complete and understandable. Choose the **simplest coherent design that satisfies the current slice and its established constraints**.

- **Minimum:** Introduce only the concepts, responsibilities, data structures, and abstraction layers justified by current requirements, existing architectural contracts, genuine domain distinctions, or concrete quality needs. Do not build flexibility for hypothetical future requirements.
- **Sufficient:** Cover the full approved scope, including relevant contracts, invariants, important failure paths, and correctness, security, or operational constraints. Simplicity is not permission to omit required behavior or guarantees.
- **Comprehensible:** Make responsibilities, relationships, and principal execution paths easy for a developer to explain and trace. Avoid indirection that adds mental steps without making the design clearer. Keep useful separations even when they require more code or components.

These principles concern **necessary conceptual complexity**, not the fewest classes, shortest pseudocode, or smallest document. Follow the project's language, existing architecture, and conventions; do not impose a programming paradigm across projects.

Before adding a significant new component, interface, wrapper, pattern, or data structure, apply this decision sequence:

1. **Need:** Identify the current requirement, established constraint, meaningful domain responsibility, or concrete clarity/correctness benefit it serves. If none exists, omit it.
2. **Reuse:** Check whether an existing component, established project pattern, or native language/platform capability satisfies the need without a new concept. Prefer reuse unless it obscures responsibility or compromises the required behavior.
3. **Simplify:** Consider a more direct design. Would removing or merging the proposed abstraction materially harm a current requirement, a correctness guarantee, or human comprehension? If not, remove or merge it.
4. **Complete:** Recheck the simpler design against all requirements and important failure paths. Do not trade away correctness or a meaningful responsibility boundary for fewer components.

A named design pattern, possible future reuse, or a plausible explanation alone does not establish necessity. Conversely, a clear domain concept can be justified by its own responsibility even when it has one implementation or caller. Prefer incremental architectural evolution when later slices provide real evidence for additional abstractions.

---

## 2. Required Implementation Slice Design Structure

Every Implementation Slice Design must follow this information hierarchy.

The section order is fixed, but the depth of explanation should adapt to the complexity of the slice.

### 2.1 Purpose

Explain:

- What problem this slice solves.
- What capability will become available after implementation.
- How this slice fits into the larger system, when relevant.
- What is intentionally outside its scope, if clarification is needed.

Use concise, plain language.

Prefer a concrete usage scenario when it improves understanding.

### 2.2 New Concepts & Responsibilities

Introduce the significant concepts required by this slice.

For each concept, explain:

- **Concept:** What is being introduced?
- **Responsibility:** What does it own or manage?
- **Rationale:** Why is it needed?
- **Relationships:** How does it interact with other components?

Distinguish newly introduced concepts from existing components being reused.

Explain meaningful architectural boundaries, such as separating a CLI adapter from domain logic.

Use a compact component diagram when relationships are difficult to explain through prose alone.

Do not introduce unnecessary abstractions merely to satisfy a template.

Prefer direct responsibilities and interactions over pass-through layers. For a non-obvious new abstraction, explain what present need would become harder to satisfy if it were removed or merged with an existing component. Do not demand elaborate justification for self-evident domain concepts.

### 2.3 Data Structures

Describe new or materially changed data structures.

Include, where relevant:

- Data structure name and purpose.
- Important fields and their types.
- Field meanings and constraints.
- Relationships to other structures.
- Persistence requirements, if applicable.
- Rationale for significant structural decisions.

Use compact schemas or tables.

Do not specify implementation-level representations unless they are part of the intended design contract.

Do not invent unnecessary fields or anticipate data structures belonging to future slices.

Prefer reusing or extending an existing structure when its ownership and invariants remain clear, rather than introducing a parallel representation without a current need.

### 2.4 Design Rationale

**Design rationale is mandatory for significant design decisions.**

Explain why the proposed architecture and behavior were chosen. Give each reason a heading such as `RATIONALE-001 · Cap refunds at the amount collected`. Use each Rationale ID once per design version so readers can find the reason from any Block that cites it.

Prioritize decisions affecting:

- Component responsibilities and boundaries.
- Data ownership and persistence.
- State transitions.
- Concurrency and consistency.
- Error-handling semantics.
- Extensibility required by current scope or established constraints, and meaningful trade-offs.
- Correctness guarantees.

For each significant decision, communicate:

1. What problem or risk exists?
2. What design decision addresses it?
3. Why is that decision appropriate?
4. What guarantee or trade-off results?

Explain the specific problem prevented by a technical mechanism.

Avoid vague statements such as "ensure safety", "handle concurrency", "maintain consistency", or "use atomic operations" without clarifying what those guarantees mean.

Distinguish separate correctness guarantees when they address different failure modes.

Explain the required behavior without unnecessarily prescribing low-level implementation mechanisms.

Do not narrate trivial programming decisions or provide exhaustive alternative analyses when they do not improve comprehension.

Do not justify additional layers solely by naming a design pattern or claiming possible future extensibility. Explain the concrete need that the simpler alternative cannot satisfy as clearly or safely today.

### 2.5 Structured Behavioral Pseudocode

Describe the proposed public interfaces and their execution behavior.

Use the [Structured Behavioral Pseudocode specification](behavioral-pseudocode-specification.md) for the default presentation and examples. Section 3 describes how to organize the material in a Design Draft.

### 2.6 Critical Invariants

List only the important conditions that the implementation must preserve.

Focus on:

- Data integrity.
- State consistency.
- Behavioral guarantees.
- Critical ordering constraints.
- Concurrency guarantees.
- Prohibited state transitions or side effects.

Avoid repeating routine validations or restating the entire pseudocode.

### 2.7 Unresolved Design Decisions

Include this section only when material questions remain unresolved.

For each unresolved issue:

- State what is unknown or ambiguous.
- Explain why it affects the proposed design.
- Present a reasonable recommendation when possible.
- Identify what requires human confirmation.

Do not silently invent significant requirements.

Do not treat unresolved design decisions as approved behavior.

---

## 3. Structured Behavioral Pseudocode Authoring Standard

### 3.1 Purpose

Structured Behavioral Pseudocode is a **human-readable behavioral and structural contract**. It records the required behavior and the significant architecture the reviewer is asked to approve. The coding agent can choose how to organize production code within that contract.

Optimize simultaneously for:

- Human readability.
- Structural clarity.
- Behavioral precision.
- Implementation freedom.
- Verifiable conformance.

### 3.2 Define Public Structure

Show the proposed classes, modules, or components and their meaningful public methods.

For each public method, specify:

- Method name and owning component.
- Input parameters and relevant types.
- Output and result structure.
- Observable errors or failure outcomes.
- Main execution behavior.

Use naming conventions familiar to the target programming language when helpful.

Do not implement complete executable method bodies.

Do not enumerate private helper methods unless their responsibilities represent important design decisions.

Do not add public interfaces, services, or wrappers solely to make the pseudocode appear more modular. The documented structure must reflect responsibilities that the design actually needs.

### 3.3 Use Behavior-Oriented Natural Language

Describe conditions, actions, and results in the reader's working language. Indent nested paths and use language-independent keywords when they help readers follow the flow. See the [specification's examples](behavioral-pseudocode-specification.md#examples) for guidance on the level of detail.

### 3.4 Control-Flow Readability

Make each meaningful execution path easy to follow from beginning to end.

- Show important conditions as explicit branches.
- Use indentation to make nesting visually apparent.
- Make early returns and error exits recognizable.
- Preserve meaningful execution ordering.
- Avoid hiding multiple branches inside one sentence.
- Avoid requiring the reader to mentally jump between distant steps to understand a single execution path.
- Prefer clear, locally understandable branches over excessive compression.
- Allow small amounts of repetition when they materially improve readability.
- Avoid unnecessary nesting or duplication of large logic blocks.

Do not require every `if` statement to have an `else`.

Choose the simplest control-flow representation that accurately communicates the behavior.

### 3.5 Prioritize Main Logic

The principal execution path should be immediately recognizable.

Emphasize:

- Important decisions and branches.
- State transitions.
- Significant data transformations.
- Component interactions.
- Persistence and externally observable side effects.
- Critical ordering and error outcomes.

Routine defensive programming, validation mechanics, and incidental implementation details may be summarized when they do not materially affect the human mental model.

However, do not omit behavior that affects correctness or the approved contract.

**The amount of detail should reflect its importance to comprehension, not its implementation complexity.**

### 3.6 Separate Design Rationale from Execution Flow

The Design Rationale explains **why** the system is designed this way.

The Structured Behavioral Pseudocode explains **what happens and in what order**.

Do not overload pseudocode with long architectural explanations.

Do not make the reader infer design reasoning from a sequence of technical operations.

Introduce important technical concepts and their purpose before using them in complex execution flows.

Avoid repeating the same explanations across sections.

### 3.7 Explain Correctness Guarantees Precisely

When behavior depends on concurrency, atomicity, consistency, persistence, retries, or failure recovery:

- Identify the specific guarantee required.
- Explain which failure or inconsistency it prevents.
- Distinguish meaningfully different outcomes when they require different handling.
- Make important failure paths explicit.
- Preserve the required guarantee without unnecessarily prescribing a particular API or algorithm.
- Name any approved mechanism or responsibility essential to the guarantee and explain the outcome it preserves.

Do not merge distinct correctness requirements under broad terminology.

Do not introduce domain-specific mechanisms when the design only requires a higher-level behavioral guarantee.

### 3.8 Preserve Implementation Freedom

The pseudocode should not prescribe:

- Complete executable algorithms.
- Trivial private helper methods.
- Internal variable naming.
- Routine refactoring decisions.
- Incidental library choices.
- Line-by-line source code structure.
- File creation, modification, or deletion lists.

These remain implementation decisions unless essential to the approved architecture or behavior.

File paths that are themselves part of a persistence or external interface contract may be specified.

The implementation may organize code differently from the pseudocode as long as the approved public structure, significant architectural decisions, data contracts, and observable behavior remain intact.

**The approved behavior and architecture define conformance. The coding agent chooses the source structure within those constraints.**

### 3.9 Logical Blocks

Use one fenced Pseudocode block per method. Name the owning component or namespace and show the method signature at the start. Give each Logical Block a unique ID within this design version and a title that names its purpose.

For the Design Index, put the official method fences before the first subheading of Structured Behavioral Pseudocode. Use an unlabelled fence or a `text` fence. Put explanatory examples under a subheading of that section. When translating the section titles, end the two level-two headings with `<!-- cw:design-rationale -->` and `<!-- cw:structured-pseudocode -->`, respectively. These comments identify the sections while keeping the visible headings in the reader's language.

- Group consecutive steps that do one job. Keep routine checks with the responsibility they serve. A long method can contain several Logical Blocks of different sizes.
- When behavior crosses components, show the call in the caller's Block and describe the callee's work in a Block under its own component.
- Put the marker before the first step, at that step's indentation. The referenced text runs from that step to the next marker or the end of the method.
- Use `Rationale —` for zero references, `Rationale RATIONALE-001` for one, and `Rationale RATIONALE-001, RATIONALE-002` for several. Refer to IDs in the Design Rationale section of the same draft. Several Blocks can refer to the same reason.

Block markers label text for review. Keep the original execution order, indentation, branches, and returns in the complete method. An enclosing `if` / `else`, loop, lock, or transaction can span several Block markers.

Before saving for Review, check that each kind of ID is unique in the draft, each reference resolves to a reason in that draft, and each Block has a clear owner and range. Read the main path and important branches in order. If an ID is repeated, a reference is missing, or a boundary makes control flow hard to follow, fix the draft and read it again.

#### Example

The Design Rationale section of this refund design contains these two entries.

##### RATIONALE-001 · Cap refunds at the amount collected

Subtract recorded refunds from the collected amount so a subsequent request can use only the remaining balance.

##### RATIONALE-002 · Return the original result on retry

Read and record refunds under the same payment lock so a retry can find the original result.

The Structured Behavioral Pseudocode section uses four Logical Blocks in the refund method and a separate Block in the ledger.

```text
RefundService
  refund(payment_id, amount, currency, request_id) -> RefundResult
    BLOCK-001 | Check the request | Rationale —
    IF either the payment ID or the request ID is missing
      RETURN a missing identifier result.
    IF the amount is not a positive integer
      RETURN an invalid amount result.
    IF the currency is missing
      RETURN a missing currency result.

    BLOCK-002 | Load payment and handle retries | Rationale RATIONALE-002
    Hold the ledger's lock for this payment while reading, deciding, and recording.
      Look up the payment.
      IF it does not exist
        RETURN a payment not found result.
      IF the payment currency differs from the request currency
        RETURN a currency mismatch result.
      Look for a recorded refund for this payment and request ID.
      IF a refund was already recorded for that request ID
        IF its amount differs from the requested amount
          RETURN a request ID conflict.
        RETURN the original refund result.

      BLOCK-003 | Calculate the remaining balance | Rationale RATIONALE-001, RATIONALE-002
      IF the payment has not been collected
        RETURN a payment not collected result.
      Subtract the total of recorded refunds from the collected amount.
      IF the remaining balance is zero or less
        RETURN a balance exhausted result.
      IF the requested amount exceeds the remaining balance
        RETURN an amount exceeds balance result.

      BLOCK-004 | Record the refund and return | Rationale RATIONALE-002
      Ask RefundLedger to record the refund for this payment and request ID,
        including the amount, currency, and balance after this refund.
      IF recording fails
        RETURN a refund not recorded result.
      RETURN the recorded refund result.
```

```text
RefundLedger
  append_refund(payment_id, request_id, amount, currency, remaining_after) -> RefundEntry or failure
    BLOCK-005 | Save the ledger entry | Rationale RATIONALE-002
    Save the refund and its result, including the balance after the refund, while the caller holds the lock.
    IF saving fails
      RETURN failure.
    RETURN the new record.
```

The lock in `BLOCK-002` covers the balance check in `BLOCK-003` and the call to record the refund in `BLOCK-004`. A payment of 100 with 30 already refunded leaves 70 available. A request for 80 returns from `BLOCK-003`, before the ledger call. A retry with the same request ID and amount returns from `BLOCK-002`.

---

## 4. Presentation and Information Density

Use the representation that minimizes the effort required to understand the design.

Prefer:

| Information | Preferred representation |
|---|---|
| Purpose and scope | Concise prose |
| New concepts and responsibilities | Short explanations |
| Component relationships | Simple diagram when useful |
| Data structures | Compact schema or table |
| Design decisions | Problem → Decision → Rationale |
| Execution flow | Indented behavior descriptions with optional control-flow keywords |
| Complex branching | Explicit conditional structure |
| State transitions | Transition table when useful |
| Critical invariants | Short, precise statements |

Do not use diagrams, tables, or extra sections merely for decoration or consistency.

Avoid excessively condensed, awkward natural language that makes straightforward logic difficult to understand.

Do not optimize for the shortest output.

Do not equate more detail with better comprehension.

**The correct level of detail is the minimum needed to communicate an accurate mental model without hiding significant decisions or behavior.**

---

## 5. Design Boundaries

The Design stage defines:

- The slice's intended capability.
- Significant concepts and responsibilities.
- Important architectural relationships.
- New data contracts.
- Public interfaces.
- Expected behavior and state transitions.
- Critical correctness guarantees.

It does not need to determine:

- Every source file to create or edit.
- Every private method.
- Every low-level API.
- Every defensive check.
- Every internal implementation technique.

Do not substitute a speculative file change plan for a design explanation.

Implementation details should only be elevated into the design contract when they materially affect architecture, externally observable behavior, correctness, or human understanding.

---

## 6. Human-Comprehension Self-Review

Before presenting an Implementation Slice Design for approval, perform an internal review from the perspective of an experienced developer unfamiliar with the proposed implementation.

Check:

1. **Purpose:** Can the reader quickly explain what the slice accomplishes?
2. **Concepts:** Are the significant new concepts and responsibilities understandable?
3. **Rationale:** Is it clear why important design decisions were made?
4. **Mental Model:** Can the reader reasonably predict the structure and behavior of the eventual implementation without unnecessary indirection?
5. **Control Flow:** Can the reader follow each major path and its outcome in the domain language?
6. **Correctness:** Are critical guarantees and failure conditions expressed precisely?
7. **Information Density:** Have routine details been compressed while important reasoning and behavior remain visible?
8. **Implementation Freedom:** Are significant architecture and required behavior clear enough that the agent can choose the remaining implementation details?
9. **Verifiability:** Can behavioral requirements and acceptance test scenarios be derived from the design without guessing significant missing requirements?
10. **Minimum:** Does each non-obvious new component or abstraction serve a present need? Could existing functionality or a simpler arrangement satisfy that need just as clearly?
11. **Sufficient:** Does the simplified design still cover the complete slice, applicable existing contracts, critical guarantees, and important failure outcomes?

Revise the presentation when necessary.

Perform this review internally. Do not append a self-assessment checklist or a description of the review process to the final design.

---

## 7. Approval Readiness

An Implementation Slice Design is ready for human approval when:

- Its purpose and scope are clear.
- Significant new concepts and data structures are explained.
- Important design decisions include meaningful rationale.
- The Structured Behavioral Pseudocode communicates the main logic and execution paths clearly.
- Critical behavioral and architectural guarantees are explicit.
- No material unresolved decision is silently treated as finalized.
- The design is sufficiently precise to support subsequent implementation and conformance verification.
- The proposed concepts and abstraction layers have passed the Minimum Sufficient, Comprehensible Design review; no speculative machinery remains, and no required behavior was removed merely to make the design smaller.

The human should be able to understand **what will be built, why it will be built that way, and how its principal behavior will work**, without needing to read production implementation code.

**The design document is an interface for human understanding and approval, not merely an intermediate artifact for code generation.**

## Stable targets for Design Review

Use level-three headings with the ID, middle dot, and title for individually reviewable elements. Use `CONCEPT-001` and `RESPONSIBILITY-001` under New Concepts & Responsibilities and `DATA-STRUCTURE-001` and `DATA-FLOW-001` where you discuss data structures or flows. Use the existing `RATIONALE-001` headings and `BLOCK-001` markers for rationales and Logical Blocks. Give each element its own ID. Keep IDs when the same element moves or is renamed. Retire IDs when an element is removed and assign fresh IDs to replacements. Leave out template entries that do not apply.
