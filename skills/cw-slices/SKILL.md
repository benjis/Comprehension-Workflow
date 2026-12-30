---
name: cw-slices
description: Break a behavior-only specification into vertical, comprehension-sized implementation slices with explicit blocking edges, User Story references, and high-level risk hints. Works in both local repositories (.cw/slices/<slice-id>/slice.md) and pure chat environments (zip archive). Use when the user wants to run /cw-slices or slice a spec into ready-for-design units for cw-design.
---

# `cw-slices` - Comprehension-First Vertical Slicing

Break a behavioral specification into a set of vertical **slices** ready for downstream `cw-design` (Rolling Design). Each slice declares its **blocking edges**, maps to exact **User Story** numbers, and carries an upstream **Risk Hint** so the developer immediately knows where to focus review attention.

This skill sizes work by **human comprehension heuristics and risk isolation** - not arbitrary User Story counts - and keeps every slice strictly behavioral so concrete design decisions remain in `cw-design`.

## 1. Entry & Context

1. Match the developer's working language for both the alignment quiz and all generated slice files.
2. **Environment-aware context loading**:
   - **In a local repository**: Read the target spec at `.cw/specs/<spec-name>.md` and shared domain terms at `.cw/terminology.md` (if present).
   - **In a pure chat environment** (no local filesystem): Work from the attached or in-conversation spec and `terminology.md`. Never fail or insist on reading local `.cw/` paths.
3. Derive a short kebab-case `<prefix>` from `<spec-name>` (matching `/^[a-z0-9]+$/` or short kebab-case) so every slice gets a collision-free `<slice-id>` in the format `<prefix>-<NN>-<slug>` (strictly matching `/^[a-z0-9]+(?:-[a-z0-9]+)*$/`).

## 2. Slicing Principles

### 2.1 Comprehension Size (Objective Heuristics)

Do not split mechanically by User Story count. One complex story may deserve its own slice; three simple, tightly coupled stories may belong together. Size every slice against three objective behavioral heuristics:

1. **One Core Mechanism**: You can explain what the slice delivers in 1-2 plain sentences without gluing two unrelated behaviors together with "and also...".
2. **Bounded Decision Surface**: The slice introduces at most **1-2 core hard problems or unknowns**. If a single slice tries to solve state persistence, concurrency, and failure recovery all at once, split it.
3. **Focused Verification**: Its end-to-end behavior can be verified with **2-5 clear, observable acceptance criteria**. If the checklist bloats beyond that, the slice is too big.

### 2.2 Risk Isolation & Risk Hint

- **Separate high-risk core mechanics from low-risk routine behavior**: Never bundle high-level system/domain risk (such as core state management, concurrency, failure recovery, security/permission boundaries, or external system integration) with trivial formatting or read-only polish in the same slice.
- Tag every slice with a **`Risk Hint: High`** or **`Risk Hint: Low`** plus a 1-line rationale detectable directly from `spec.md`:
  - `High`: Introduces high-level domain/system risk (core state, concurrency, failure recovery, security boundaries, or complex business rules) that warrants deep human review.
  - `Low`: Routine behavior, read-only views, or straightforward extensions with minimal blast radius.
- *Important boundary*: `Risk Hint` is an upstream planning signal to help the human budget review attention - it is distinct from and never overrides downstream low-level irreversible trade-off checks during `cw-design` or automated orchestration.

### 2.3 Vertical Tracer Bullets & Blocking Edges

- Each slice cuts a narrow, complete, end-to-end behavioral path that is independently verifiable on its own (vertical, never a horizontal layer slice).
- **Tracer Bullet Path (Phase 1 Backbone vs. Phase 2 Enhancements)**: Identify the minimal end-to-end subset of slices that connects all system layers and proves the core user capability works for real. Tag those backbone slices `Tracer Bullet: Yes` (Phase 1: Core Backbone — execute first to retire integration risk and lock in code conventions) and all remaining slices `Tracer Bullet: No` (Phase 2: Enhancements).
- Declare minimal **blocking edges** (`Blocked by`): list only slices that genuinely gate this slice's execution. Independent slices should remain unblocked so they can be executed in any order or in parallel.
- **100% User Story Coverage**: Reference exact `spec.md` User Story numbers (for example, `#1, #2`) without copying story text. Verify that every User Story in the spec is covered by at least one slice.

### 2.4 Anti-Pollution Rule (Behavior Only)

- Write `What to build` and acceptance criteria in plain, observable behavioral terms using the canonical `terminology.md` vocabulary.
- Do **not** invent CLI flags, environment variable names, file paths, database schemas, or interactive sub-menus. Leave concrete interface shape and optional knobs to `cw-design`.

### 2.5 Exception: Wide Refactors (Expand-Contract)

When a mechanical change (such as renaming a shared symbol or changing a core contract) fans across too many call sites to land green in one vertical slice, sequence it as **expand-contract**:

1. **Expand**: Add the new form beside the old so nothing breaks.
2. **Migrate**: Update call sites in blast-radius-sized batches, each blocked by the expand slice.
3. **Contract**: Remove the old form once no caller remains, blocked by all migrate batches.

## 3. Interactive Alignment (Mental Model & Granularity Quiz)

Before generating any files, present the proposed slice breakdown as a compact numbered list (or table) so the developer can build a fast mental model of the entire batch. For each slice, show:

- **Slice ID & Title** (e.g., `v010-01-scope-gate: ...`)
- **Blocked by** (slice IDs, or `None`)
- **Tracer Bullet** (`Yes` — Phase 1 Core Backbone / `No` — Phase 2 Enhancement)
- **User Stories** (`#X, #Y`)
- **Risk Hint** (`High` / `Low` + short reason)
- **What it delivers** (1-2 plain sentences of end-to-end behavior)

Also confirm **100% User Story coverage** (e.g., `Coverage: 12/12 User Stories mapped`).

Ask the developer to confirm or adjust:

- Does each slice satisfy One Core Mechanism, Bounded Decision Surface, and Focused Verification?
- Are the blocking edges minimal and accurate?
- Does the `High` vs. `Low` risk split match where you want to spend review attention?
- Does the `Tracer Bullet: Yes` subset form the thinnest end-to-end backbone to retire integration risk first?

Iterate until the developer approves the breakdown.

## 4. Publish Slices & Handoff

Once approved, generate one Markdown file per slice using the template below (never combine multiple slices into a single file).

### Slice Template (`slice.md`)

```markdown
# <NN>: <Slice Title>

**Spec:** <spec-name>

**Blocked by:** <slice-id>, <slice-id> (or `None (can start immediately)`)

**User Stories:** #X, #Y

**Risk Hint:** High | Low - <1-line rationale>

**Tracer Bullet:** Yes | No

**Status:** ready-for-design

**What to build:** Plain-language description of the end-to-end observable behavior this slice delivers, using canonical terminology and avoiding speculative interface knobs or internal design details.

- [ ] Observable acceptance criterion 1
- [ ] Observable acceptance criterion 2
```

### Delivery

- **In a local repository**: Write each slice to `.cw/slices/<slice-id>/slice.md` (creating the slice directory if needed, without touching any existing `design.md` or `build-design.md`).
- **In a pure chat environment**: Package all `<slice-id>/slice.md` files into a single downloadable `.zip` archive structured so it can be extracted directly into `.cw/slices/`.

### Handoff

1. Summarize the generated slices (total count, `High` vs. `Low` risk split, the Phase 1 `Tracer Bullet: Yes` backbone execution path, and the starting frontier slices with `Blocked by: None`).
2. State the next step clearly:
   - `"Slices are ready. Start the first unblocked slice with /cw-design, or run your outer-loop orchestrator against .cw/slices/."`
