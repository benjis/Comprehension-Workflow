# {{slice_title}}

- Slice ID `{{slice_id}}`
- Design Version `{{design_version}}`

## Purpose

<!-- Explain the scope. Where relevant, cite the developer's design and identify the choices it constrains. -->

## New Concepts & Responsibilities

### CONCEPT-001 · {{concept_title}}

{{what_the_concept_means_and_why_it_is_needed}}

### RESPONSIBILITY-001 · {{responsibility_title}}

{{owner_responsibility_and_major_calls}}

<!-- When useful, use these Responsibility entries for the Design Skeleton.
Show each important operation's owner, purpose, typed inputs, result, and effects.
Refer to its data shape or Logical Block for details. For a small slice, a sentence can be enough. -->

## Data Structures

### DATA-STRUCTURE-001 · {{data_structure_title}}

{{structure_kind_and_purpose}}

<!-- Use a short list or table for field names, types, meanings, and guarantees.
Show a representative value when useful. Explain absence, ownership, and updates where they matter. -->

### DATA-FLOW-001 · {{data_flow_title}}

{{where_the_data_comes_from_and_where_it_goes}}

## Design Rationale <!-- cw:design-rationale -->

<!-- Repeat the heading for each reason and give it a unique ID within this design version. -->
### RATIONALE-001 · {{rationale_title}}

{{problem_choice_relevant_alternative_and_trade_off}}

## Structured Behavioral Pseudocode <!-- cw:structured-pseudocode -->

[Structured Behavioral Pseudocode specification](../.agents/skills/comprehension-design/references/behavioral-pseudocode-specification.md)

<!--
Use Behavior-Oriented Natural Language. State the required behavior and significant design decisions.
Use domain terms and optional control-flow keywords. Show the outcomes and relevant state changes.
Use the same names and types as the responsibility map and data shapes. Make the meaning of special values clear.
Use one unlabelled or text fence per documented operation and keep its control flow and indentation.
Place each Block marker just before its first step, at that step's indentation.
Use Rationale — for zero references. List multiple IDs separated by commas.
-->

```text
{{component_or_namespace}}
  {{method_signature}}
    BLOCK-001 | {{logical_title}} | Rationale RATIONALE-001
    IF {{business condition}}
      {{effects or state guarantees for this path}}
      RETURN {{named outcome and result values}}.
    {{main action, important calls, and state changes}}
    RETURN {{success outcome and result values}}.
```

## Critical Invariants

## Unresolved Design Decisions

<!-- Omit when there are no material questions. For each open choice, show the impact, options, and decision needed. -->
