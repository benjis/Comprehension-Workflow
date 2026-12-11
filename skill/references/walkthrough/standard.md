# Walkthrough Quality Standard

By default, explain code like a live debugger (`byebug` / `debugger`) tracing real data through the system. Keep explanations thorough, visual, and grounded in exact source lines. Scale the depth to the requested target granularity, and apply any developer `policies/walkthrough.md` preferences to trim, fold, or customize the presentation.

## Depth by Target Granularity

- **Slice / module / multi-file level**: Focus on the global Mermaid architecture diagram, module responsibility boundaries, and main data flow. Do not expand every method line-by-line.
- **Method / local snippet level**: Expand the full Debugger perspective — Data Transformation Trace (step-by-step table or value snapshots), Annotated Code Walkthrough with side-by-side notes, and Comprehension Gotchas.

## Mermaid Syntax Rules

- Always use prefixed `snake_case` for Mermaid node IDs (for example, `step_call`, `node_class`, `n1`). Never use Mermaid reserved keywords (`call`, `end`, `class`, `click`, `style`, `subgraph`) directly as node IDs.
- Always wrap node display labels in double quotes (for example, `step_call["ContactImporter#call"]`) so method names and symbols (`#`, `:`, `()`) render safely.

## Four-Section Structure

### 1. Global Mental Model

- Start with a **Mermaid flowchart or call-chain diagram** showing the core components, call relationships, and data flow so the reader grasps the whole picture in 10 seconds. (For a tiny expression selection, skip the large diagram and focus directly on the expression.)
- When helpful, include a compact class or module skeleton with real source signatures for the major operations.

### 2. Data Transformation Trace (Required)

- Pick **1–2 representative concrete inputs** covering at least **one happy path** and **one key error or boundary path**.
- Use a **step-by-step trace table** (`Step | Method | Input Shape | Output & State Change`) or **annotated value snapshots** (JSON or target-language object literals) to show exact field changes, type conversions, and state transitions after each key step.
- Distinguish evidence sources explicitly: label deduced examples as **Illustrative** (derived from reading the source) vs. **Real test fixture** or **Executed trace** (only when backed by actual test or command evidence).

### 3. Annotated Code Walkthrough

- Show the key source excerpts alongside native host file/line links.
- Explain important branches, error paths, invariants, state changes, concurrency boundaries, and *why* the code is written that way right next to the code, rather than writing disconnected prose.
- Summarize routine delegation and trivial helpers briefly.

### 4. Comprehension Gotchas

Identify and highlight implicit side effects, edge-case traps, and potential readability issues using these six barrier categories:

| Barrier | What to explain |
| --- | --- |
| Knowledge gap | Explain unfamiliar syntax, library calls, or concepts with a small example. |
| Expression barrier | Unpack compressed or implicit expressions and offer a clearer form only if helpful. |
| Data shape barrier | Show actual keys, values, ownership, and mutability or immutability guarantees. |
| Business contract barrier | Trace meaningful return outcomes and flag scalars overloaded with multiple meanings. |
| Design barrier | Trace responsibilities and dependencies; cite documented rationale and label inference. |
| Behavioral conformance concern | Compare observed code with the Approved Design or requirements without altering code. |

## Grounding & Personalization

- Read the actual source before explaining; a symbol name alone supplies no behavioral guarantee.
- Distinguish what the source shows, what tests demonstrate, what the Approved Design requires, and what you infer.
- If `policies/walkthrough.md` is configured, follow it to simplify, fold code excerpts, skip basics, or switch diagram styles; otherwise use this full four-section default.
