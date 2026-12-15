# {{slice_title}}

## Goal & Scope

> Optional: list **Open Decisions** at the top if anything needs the developer's call before approval.

{{two_or_three_sentences_on_what_it_does_and_explicitly_does_not_do}}

## Usage

```text
# Annotated happy path + main error path in target language (or `diff` for Before / After changes)
```

## Sketch & Data

> Optional Mermaid diagram: include only when warranted by collaborating components, non-linear states, or 3+ models (omit linear flows).

```text
# Optional minimal external input/configuration example schema (when reading YAML/JSON/API input)
```

```text
# Core types / methods: one-line responsibility comment per public/core method (no bodies or private helpers)
```

## Rules & Edge Cases

| Scenario / Condition | Expected Behavior |
| --- | --- |
| {{scenario_or_condition}} | {{atomic_expected_behavior}} |

## Trade-offs

> Omit only if there are genuinely no non-obvious trade-offs or implicit behavioral decisions.

> [!IMPORTANT]
> Optional: critical irreversible or high-risk invariant (remove if not needed).

| Decision | Chosen | Alternative | Rationale / Cost |
| --- | --- | --- | --- |
| {{decision_or_implicit_behavior}} | {{chosen_option}} | {{alternative_option}} | {{why_and_tradeoff}} |

<details>
<summary>Optional: Secondary details / verbose payloads (remove if not needed)</summary>

{{verbose_payloads_secondary_error_details_or_extended_rationale}}

</details>
