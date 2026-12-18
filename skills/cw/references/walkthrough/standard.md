# Walkthrough Quality Standard

Explain code like a senior engineer stepping through a live debugger (`byebug` / `debugger`). Keep the initial response **chat-first** and scannable in **~1–1.5 screens**, grounded strictly in real source lines and—when available—real **Runtime Trace** data. Keep presentation formatting minimal and flexible so it can evolve through real usage and `cw learn`.

## Core Rules

- **Chat-first, opt-in export**: Render the walkthrough directly in chat. **Never** write walkthrough Markdown files to disk by default (avoid repo noise and rotting docs). Export to a file only when the developer explicitly asks to export or share it.
- **Structural Signal & 3–5 High-Value Breakpoints**: Focus strictly on **Structural Signal** — complex data-shape transformations, object construction, state transitions, key branch decisions, and external boundary I/O. Skip scalar micro-operations (simple string casing, arithmetic, boilerplate, trivial passthroughs, and obvious getters/setters).
- **Noise-Free Runtime Presentation vs. Static Fallback**:
  - When **Runtime Trace** data (`Executed trace`) is captured, present the end-to-end explanation directly in chat **without** displaying source badges, test commands, or internal capture/evidence metadata.
  - When runtime capture is unavailable (**Static Fallback**), display a concise top-level notice stating that runtime trace was unavailable and the explanation is derived statically from source (`Illustrative` / `Real test fixture` as applicable).
- **Conditional Mermaid**: Omit diagrams for single-method or local traces. Include a purpose-fit diagram (`sequenceDiagram`, `stateDiagram-v2`, or `flowchart`) only for multi-file or slice-level overviews, following [Design Standard Mermaid Syntax Rules](../design/standard.md#mermaid-syntax-rules).

## Debugger-Style Structure

1. **State-Delta Table (1 Happy Path)**:
   Trace **1 concrete sample input** across the 3–5 breakpoints, showing only what changed at each step:

   | Breakpoint | Key Input / State | Decision / Transformation | Output / State Delta |
   | --- | --- | --- | --- |
   | `Class#method` (line) | Minimal relevant input | Branch taken or transform | Only fields/state that changed |

2. **Focused Excerpts + Inline Annotations**:
   Show only the **15–30 trickiest lines** with native file/line links and concise inline comments placed **directly above** the corresponding code lines (no disconnected line-number explanations below the code block).
3. **1 Key Edge Path & Gotchas *(collapsible)***:
   When helpful, tuck **1 critical error or boundary path** (plus any implicit side effect or conformance gotcha) inside a `<details><summary>Edge Path & Gotchas</summary>...</details>` block so the main view stays scannable.
4. **Interactive "Step Into" Follow-Ups**:
   End every walkthrough with **2–3 specific "Step Into" targets** (for example, a callee method, error branch, or upstream caller) so the developer can drill deeper on demand.

Apply any configured `policies/walkthrough.md` (or `policies/walkthrough/*.md`) preferences on top of this default.
