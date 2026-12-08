# Walkthrough Quality Standard

Explain the actual implementation at the depth needed for the developer's question. Use plain language, stable domain names, and exact source references. Scale the explanation to the target and follow-up.

## Give a mental model first

For a substantial file or change, state the primary responsibility. Show the key components, how major calls connect, the data they share, and the main execution flow. When useful, give a compact class or component skeleton with real source signatures for significant operations. For a small selection, start with the expression or branch the developer asked about.

## Show contracts, data, and state

- **Method contracts.** Explain the important inputs, dependencies, return meanings, and effects. Distinguish success, failure, pending, errors, exceptions, zero, and absence where the actual code does. If a scalar carries several business meanings, name each path and flag the readability problem separately.
- **Data shapes.** Show the type or structure, important fields or key/value pairs, ownership, and representative values. Explain the lifecycle, guarantees, and mutability when they matter. Describe an immutability guarantee only when the source supports it.
- **State transitions.** Show the starting state, operation, important intermediate changes, and resulting state. Include ordering, updates, side effects, and the reason for the transition where supported. Use a short trace table or diagram when it makes state easier to follow.

Give more detail to business rules, error paths, numerical rules, ordering and retries, state changes, concurrency boundaries, and consequential design decisions. Summarize simple delegation, assignments, and routine helpers. Choose the smallest representation that helps the reader, such as prose, Markdown tables, a short excerpt, or a Mermaid diagram when supported.

## Explain beside the source

Put each explanation next to the relevant source lines or a small coherent excerpt. Label displayed annotations as explanation and keep source excerpts faithful. Use the host's native file or diff references where available. Give concrete values for a difficult result or branch. Label a worked example as illustrative, identify a real test fixture by its source, and claim an executed trace only when you have execution evidence.

## Identify what makes the code hard to understand

| Barrier | What to explain |
| --- | --- |
| Knowledge gap | Explain the unfamiliar syntax, library call, or concept with a small example where useful. |
| Expression barrier | Explain the current expression and point out the implicit or compressed part. Offer a clearer form only when it would help. |
| Data shape barrier | Show the actual keys, values, ownership, and guarantees. |
| Business contract barrier | Trace the meaningful outcomes and explain how the return values represent them. |
| Design barrier | Trace responsibilities and dependencies. Give documented rationale where it exists and label inference. |
| Behavioral conformance concern | Compare the observed source with the relevant approved requirement and matching evidence. Identify contradictions without changing code or results. |

Treat an unfamiliar language feature and unclear code as different questions. A conversation may move between them. When code readability is the obstacle, explain the current behavior first, then offer a separate refinement if appropriate.

## Ground each claim and adapt the depth

Read actual source before explaining. A name alone supplies no behavioral guarantee. Distinguish what the source shows, what tests assert or demonstrate, what the Approved Design requires, documented intent, and what you infer. Identify missing evidence and explain only what the available context supports. Keep source and verification references tied to the same version.

Start concise and narrow the explanation on follow-up. Explain the missing part, add a concrete example if useful, and return to the larger flow if requested. Use the developer's demonstrated familiarity to avoid repeating basics. Prior discussion is evidence of exposure. Let the developer indicate when to move on.
