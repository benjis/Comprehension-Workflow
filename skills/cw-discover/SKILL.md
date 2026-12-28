---
name: cw-discover
description: Conduct comprehension-first batch requirement discovery or refactor existing requirements/spec documents into a clean, behavior-only specification (plus shared domain terminology). Works in both local repositories (.cw/specs/ and .cw/terminology.md) and pure chat environments. Use when the user wants to explore a new feature, clarify product requirements, sanitize an existing spec by stripping premature implementation details, or run /cw-discover before slicing and designing.
---

# `cw-discover` - Requirement Discovery & Behavioral Spec

Guide the developer through structured, comprehension-first requirement discovery - or refactor existing requirements/spec documents - and synthesize the settled decisions into a clean, behavior-only specification.

This skill separates **what we are building and why** from **how it is designed**. Concrete interfaces, configuration knobs, schemas, and internal modules belong to downstream `cw-design` slices - never here.

## 1. Entry & Context

1. Match the developer's working language for both the interview and all generated documents.
2. **Environment-aware context loading**:
   - **In a local repository**: Check `.cw/terminology.md` (if present) and relevant README files to align with existing domain terms and avoid contradicting settled conventions.
   - **In a pure chat environment** (no local filesystem): Use any attached `terminology.md` or context from the conversation. Never fail or insist on reading local `.cw/` paths.
3. Propose or derive a short kebab-case `<spec-name>` (matching `/^[a-z0-9]+(?:-[a-z0-9]+)*$/`) for the specification.
4. **Detect the entry mode**:
   - **Mode A - Greenfield Discovery** (idea, problem statement, or rough notes): Proceed directly to Section 2 (Batch Grilling).
   - **Mode B - Refine / Sanitize Existing Docs** (user attaches or references existing requirements, PRDs, or legacy specs):
     1. Audit the source document(s) to separate pure product requirements and non-negotiable technical constraints from premature implementation details (such as CLI flags, env vars, schemas, file layouts, or speculative knobs).
     2. Do **not** re-ask questions that are already clearly settled in the source documents.
     3. If blocking product forks remain, or if borderline technical details are ambiguous (unclear whether they are hard external constraints or premature design lock-in), run targeted Batch Grilling (Section 2) - explicitly flagging what you propose to strip and defer to `cw-design`.
     4. If the source documents are already unambiguous once implementation bloat is stripped, briefly summarize what was pruned and deferred to `cw-design`, then proceed directly to Section 3 (Synthesize Outputs).

## 2. Batch Grilling (Comprehension-First Discovery)

Walk down the decision tree of the problem space until no blocking product forks or ambiguous constraints remain.

### Pacing & Question Format

- Ask **3 to 5 closely related questions per batch**, grouped around a single branch of the decision tree (for example: core user flow, failure expectations, or hard constraints). Never dump a wall of 10+ unrelated questions, and avoid dragging out one question per turn.
- **Options + Implications + Recommendation**: Whenever a question involves a fork or trade-off, present concrete options in plain whiteboard language:
  - What each option gives you.
  - What it costs or restricts (**Implication**).
  - A **Recommended default** biased toward simplicity (KISS) and minimal scope.
- Summarize what was just settled in 1-2 lines before opening the next batch so the developer always keeps a clear mental model.

### Scope Boundary (Constraints vs. Design)

- **Discover (In Scope)**:
  - Product goals, target actors, and observable end-to-end behaviors.
  - Domain terms that could mean different things to different people.
  - Non-negotiable **technical constraints** (such as target runtime environment, hard language/stack preferences, offline/local requirements, or safety/isolation baselines).
  - Explicit non-goals (**Out of Scope**).
- **Defer to `cw-design` (Out of Scope)**:
  - Specific CLI flags, subcommand options, environment variable names, or interactive menu commands.
  - API payloads, database schemas, file formats, or internal module boundaries.
  - Convenience knobs, dual-mode compatibility options, or speculative ergonomics.

Stop grilling as soon as every blocking fork is resolved. Do not ask ceremonial or hypothetical questions.

## 3. Synthesize Outputs

Once discovery (or document sanitization) is complete, immediately synthesize the outputs without asking for a separate handoff step.

Write in plain, scannable prose (Subject -> Action -> Outcome). The spec should be thin enough to read in full without needing collapsed sections.

### 3.1 Shared Domain Terminology (`terminology.md`)

Maintain domain terms at the repository level so all specs and slices share one canonical vocabulary:

- **In a local repository**: Create or incrementally update `.cw/terminology.md` with any newly settled terms (never overwrite unrelated existing terms).
- **In a pure chat environment**: Output `terminology.md` alongside the spec (containing newly introduced or updated terms) so the developer can save or merge it into `.cw/terminology.md`.

```markdown
# Domain Terminology

| Term | Meaning |
| --- | --- |
| **<Term>** | Plain-language definition used consistently across specs and slices. |
```

### 3.2 Behavioral Specification (`<spec-name>.md`)

```markdown
# Specification: <Project or Feature Name>

## Problem Statement

One concise paragraph explaining the problem from the user's perspective.

## Solution

One concise paragraph explaining the solution from the user's perspective in purely behavioral terms.

## Key Decisions

| ID | Decision | Rationale & Implication |
| --- | --- | --- |
| `D1` | Settled product decision or non-negotiable constraint. | Why we chose it and what trade-off we accepted. |

## User Stories

1. As an <actor>, I want to <observable behavior>, so that <user value or outcome>.

## Global Testing Seam

*(Optional - omit if no shared cross-slice verification strategy is needed.)*

3 to 5 lines describing the shared black-box verification approach across slices (what external behavior is observed and what external dependencies are stubbed). Leave slice-level test cases and TDD details to `cw-design` and `cw-build`.

## Out of Scope

- Explicit non-goal or boundary written as a clear guardrail for downstream agents.

## Further Notes

- **Canonical Terminology**: Shared domain terms are defined in `.cw/terminology.md`.
- *(Optional)* Pointers to related repository documents or layout conventions.
```

### Pre-Write Self-Audit

Before delivering the outputs, check every line against three rules:

1. **No Design Leakage**: Are all User Stories purely behavioral? If any story specifies a concrete flag, env var, file path, or internal mechanism not mandated as a hard external constraint, rewrite it as observable user behavior.
2. **Terminology Consistency**: Does every section use the exact terms defined in `terminology.md` without inventing synonyms?
3. **Human Scannability**: Can an engineer read the entire spec in 2-3 minutes and hold the complete product picture in their head?

## 4. Handoff

1. **Deliver**:
   - **In a local repository**: Write `.cw/specs/<spec-name>.md` and create/update `.cw/terminology.md`.
   - **In a pure chat environment**: Deliver `<spec-name>.md` (and `terminology.md` if terms were added/updated) as downloadable Markdown files.
2. Summarize the settled scope, key decisions, and (in Mode B) any implementation details intentionally deferred to `cw-design` in 3-5 plain sentences.
3. State the next step clearly:
   - For multi-slice work: `"Spec is ready. Next step: run /cw-slices."`
   - If discovery revealed the entire feature fits in a single small slice: `"This fits in a single slice. You can go straight to /cw-design."`
