# {{slice_title}}

## Goal & Scope

> Optional: list **Open Decisions** at the top if anything needs the developer's call before approval.

{{two_or_three_sentences_on_what_it_does_and_explicitly_does_not_do}}

## Usage

```text
# Happy path + main error path in the target language
```

## Sketch & Data

Prefer a Mermaid call-chain diagram plus a concise code skeleton (classes, data structures, and method signatures without method bodies) over plain-text bulleted lists:

```mermaid
flowchart LR
  step_one --> step_two --> step_three
```

```text
# Optional minimal external input/configuration example schema (required when the slice reads YAML/JSON config or external API input)
```

```text
# Core types / methods: every public and core collaboration method must include a concise one-line responsibility comment (no method bodies or premature private helpers)
```

## Rules & Edge Cases

- {{business_rules_validations_errors_ordering_or_immutability_not_obvious_from_above}}

## Trade-offs

> Optional: omit this section if no real alternatives existed.

- Choose {{option_a}} over {{option_b}} because {{reason}}.
