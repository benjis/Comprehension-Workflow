---
name: comprehension-design
description: Draft or revise an Implementation Slice Design for the Comprehension Workflow. Use when that workflow enters Design for a selected slice, including after submitted feedback, rejection or a recorded design defect.
metadata:
  internal: "true"
---

# Design

Read the [design and writing standard](references/design-standard.md) and the [Structured Behavioral Pseudocode specification](references/behavioral-pseudocode-specification.md) before writing. Use the [design draft template](../../../templates/design-draft.md) and the [design artifact contract](../../../templates/artifact-contract.md#design-and-review).

Before drafting or revising, run `personal-policy design` using the [Personal Comprehension Policy guide](../comprehension-workflow/references/personal-comprehension-policy.md). Apply any returned preferences to the draft's presentation, terminology, and depth. Keep important fields and types, method contracts, business outcomes, critical invariants, consequential decisions, and material assumptions visible. If a preference conflicts with an approval or design requirement, keep the required information and explain the conflict to the developer. Continue with the Design Standard when no policy applies. Report a configured-package error as described in the policy guide.

1. Read the slice goal and scope, relevant repository context, any developer-provided design, and any decision or defect that calls for a revision. Use explicitly approved choices as constraints. Trace them to the supplied sketch, document, or discussion. Identify material assumptions and bring any proposed departure or conflict to the developer for a decision.
2. Write the complete design in the [user's working language](../comprehension-workflow/references/implementation-workflow.md#language), in the order required by the standard. Use a Design Skeleton when it helps the reader see where important work happens. If the developer supplied a skeleton, build on it. Otherwise, propose one where the slice warrants it. Show material data shapes, then use Behavior-Oriented Natural Language to make each significant operation's outcomes, state changes, and side effects clear. Explain consequential choices and surface material open decisions.
3. Review the draft against the full standard. Remove unused placeholders and template instructions. Save the exact body under its design version with the [artifact CLI](../comprehension-workflow/references/implementation-workflow.md#artifact-cli) `draft` command, then hand that file to Design Review for presentation. Keep previous versions and their records available.

The saved draft is the input to Design Review. A material open decision must be resolved in the draft before it can become the implementation contract.

## Revising a reviewed draft

At `design / revise`, read the saved decision at `feedback` or `rejection` in `resume` and open the exact draft it references. For feedback, increment the minor number and preserve the overall design direction. For rejection, increment the major number, reset the minor number to zero, and give the rejection reason priority over any annotations. For example, feedback moves `v1.2` to `v1.3`, and rejecting `v1.3` leads to `v2.0`.

1. Locate each annotation with `design-index VERSION SHA` and its stable target ID. Read the comment in context. Treat its category as intent and consider the change it calls for.
2. Trace the effects across concepts, responsibilities, the skeleton, data shapes and flows, rationales, and Logical Blocks. Check related names and contracts together. A simplification may transfer a responsibility to an existing owner. A split may give a responsibility clearer boundaries within the same component. A behavioral correction must update the relevant Logical Blocks and any related explanation or invariant.
3. Incorporate each clarification into the new Markdown draft. For instance, if a developer asks why an import needs a repository, the revised rationale should explain the ownership and failure handling it provides, or the revised design can place those responsibilities with an existing component. Remove obsolete references and pseudocode, and use Design Rationales to explain significant choices.
4. Preserve required behavior and prior constraints unless the developer explicitly changes them. If feedback conflicts with an approved requirement, surface the contradiction and ask the developer to resolve it before proceeding.
5. Check the complete revised draft for consistency, save it as a new version, and present it with a new review and Focus Basis. Keep previous Markdown drafts, decisions, and annotations available. Wait for explicit approval of the revised version before moving to requirements.
