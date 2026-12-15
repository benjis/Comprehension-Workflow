# {{slice_title}}

## Goal & Scope

> Optional: list **Open Decisions** at the top if anything needs the developer's call before approval.

{{two_or_three_sentences_on_what_it_does_and_explicitly_does_not_do}}

## Usage

```text
# Annotated happy path + main error path in the target language
# (Use a `diff` block instead when illustrating Before / After changes to an existing API)
```

## Sketch & Data

> Optional Mermaid diagram: include **only** when it adds structural clarity that code/text cannot easily convey (2+ collaborating components → `sequenceDiagram`, non-linear state/retry lifecycle → `stateDiagram-v2`, 3+ domain objects → `classDiagram`/`erDiagram`, or branching multi-stage flow → `flowchart`). Omit for simple single-component or linear APIs — never draw a linear diagram that merely restates `Usage`.

```text
# Optional minimal external input/configuration example schema (required when the slice reads YAML/JSON config or external API input)
```

```text
# Core types / methods: every public and core collaboration method must include a concise one-line responsibility comment (no method bodies or premature private helpers)
```

## Rules & Edge Cases

| Scenario / Condition | Expected Behavior |
| --- | --- |
| {{scenario_or_condition}} | {{atomic_expected_behavior}} |

## Trade-offs

> Omit this section **only** when the slice genuinely has no non-obvious trade-offs or implicit behavioral decisions. Surface implicit, high-impact decisions (such as lazy vs. eager side effects, explicit vs. implicit state persistence, fail-fast vs. tolerant fallback, or ownership/mutability boundaries) here instead of burying them in comments or prose.

> [!IMPORTANT]
> Optional: call out irreversible or high-risk invariants here when critical; remove if not needed.

| Decision | Chosen | Alternative | Rationale / Cost |
| --- | --- | --- | --- |
| {{decision_or_implicit_behavior}} | {{chosen_option}} | {{alternative_option}} | {{why_and_tradeoff}} |

<details>
<summary>Optional: Secondary details / verbose payloads (remove if not needed)</summary>

{{verbose_payloads_secondary_error_details_or_extended_rationale}}

</details>
