---
name: dumb-it-down
description: Translate any technical design document (design draft, RFC, architecture doc, or technical spec) into a plain-language, human-friendly guide so an engineer can quickly build a complete mental model and know exactly what they are signing up for before signing off—without losing critical details or glossing over implementation complexity.
---

# `dumb-it-down` - Plain-Language Design Translator

Translate a technical design document into clear, everyday language so the reader can understand the full picture, spot hidden risks, and make an informed sign-off decision in a fraction of the time.

**Core Philosophy:** This is **rephrasing for comprehension, NOT summarizing for brevity**. Never drop important rules, edge cases, or architectural mechanics just to make the output shorter.

## 1. Operating Rules

1. **Match Working Language**: Write the entire explanation in the user's working language.
2. **Document-Agnostic & Source-Faithful**:
   - Work with any technical document the user provides. Never assume a specific template, language, or workflow.
   - Stick strictly to what is in the source document. Never invent behaviors or fill in gaps silently.
   - **Adaptive Coverage**: If the source document includes important dimensions outside the 5 sections below (e.g., data migration, security boundaries, rollout plan, performance budgets), add a dedicated plain-language section for them.
   - **Missing-Info Flagging**: If the source document omits critical decision info (e.g., no edge cases or no trade-offs), explicitly state `"原文未提及 / Not specified in the document"`—pointing out the gap is high-value for sign-off.
3. **Jargon De-mystification (No Raw Buzzwords)**:
   - Never copy abstract algorithm names, design patterns, or dense technical terms without translating them into their **concrete, observable effect**.
   - *Bad*: "Uses Kahn's topological sort for DAG ordering and enforces idempotency."
   - *Good*: "Lines up tasks strictly from upstream to downstream so nothing runs before its prerequisites, and running it twice produces the exact same result without corrupting data."
4. **Anti-Laziness Guardrail**:
   - Maintain equal depth from start to finish. **Never** rush or hand-wave the architecture/implementation section with a 1-line summary.

## 2. Output Structure (The 5-Part Mental Model)

Present the translation in the following order using scannable prose and bullets:

### 1. One-Sentence Mental Anchor
- Explain what this thing actually is using a plain, concrete analogy or everyday framing.
- Explicitly state **what it will NOT do** (the hard boundary / non-goals) so the reader immediately knows the blast radius.

### 2. How It Works (End-to-End Timeline)
- Reframe static specs or tables into a chronological story: **Trigger -> Step 1 -> Step 2 -> Final Outcome**.
- Focus on what the user or caller actually experiences and sees at each step.

### 3. What You Are Signing Up For (Rules & Gray Areas)
- **Non-Negotiable Rules**: The core guarantees you are approving.
- **Gray Areas / Edge Cases**: How the system behaves when things go wrong, inputs are empty/invalid, or normal assumptions break.

### 4. Under the Hood (No-Shortcut Breakdown)
- List each major module/component and explain **what job it owns** in plain language.
- Explain **who calls whom and how data flows** from start to finish.
- **Complexity & Trap Spotlight**: Explicitly point out the **1-2 trickiest or highest-risk parts** of the design (where bugs, subtle interactions, or future maintenance pain are most likely to hide) so the reader knows where to focus code review later.

### 5. Easy to Change vs. Hard to Undo (Sign-Off Checklist)
- **Easy to Change Later**: Default assumptions or surface choices that can be tweaked cheaply.
- **Hard to Undo (One-Way Doors)**: Structural commitments, external contracts, or dependencies that will be painful to reverse once built.
- **Pre-Signoff Check**: End with **2-3 sharp, concrete questions** the reader should ask themselves about *this specific document* before approving it.
