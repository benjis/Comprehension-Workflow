# {{slice_title}}

- Slice ID `{{slice_id}}`
- Design Version `{{design_version}}`

## Purpose

## New Concepts & Responsibilities

### CONCEPT-001 · {{concept_title}}

{{what_the_concept_means_and_why_it_is_needed}}

### RESPONSIBILITY-001 · {{responsibility_title}}

{{owner_and_responsibility}}

## Data Structures

### DATA-STRUCTURE-001 · {{data_structure_title}}

{{representation_and_constraints}}

### DATA-FLOW-001 · {{data_flow_title}}

{{where_the_data_comes_from_and_where_it_goes}}

## Design Rationale <!-- cw:design-rationale -->

<!-- Repeat the heading for each reason and give it a unique ID within this design version. -->
### RATIONALE-001 · {{rationale_title}}

{{choice_reason_and_observable_result}}

## Structured Behavioral Pseudocode <!-- cw:structured-pseudocode -->

[Structured Behavioral Pseudocode specification](../.agents/skills/comprehension-design/references/behavioral-pseudocode-specification.md)

<!--
Use Behavior-Oriented Natural Language. State the required behavior and significant design decisions.
Use domain terms and optional control-flow keywords. Show the outcomes and relevant state changes.
Use one unlabelled or text fence per method and keep its control flow and indentation.
Place each Block marker just before its first step, at that step's indentation.
Use Rationale — for zero references. List multiple IDs separated by commas.
-->

```text
{{component_or_namespace}}
  {{method_signature}}
    BLOCK-001 | {{logical_title}} | Rationale RATIONALE-001
    IF {{condition described in domain terms}}
      RETURN {{outcome for this condition}}.
    {{main action and required state change}}
    RETURN {{success result}}.
```

## Critical Invariants

## Unresolved Design Decisions
