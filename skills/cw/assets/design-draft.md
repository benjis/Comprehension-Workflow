# {{slice_title}}

## Goal & Scope

> Optional: list **Open Decisions** at the top if anything needs the developer's call before approval.

{{two_or_three_sentences_on_what_this_slice_delivers}}

<details>
<summary>Agent Guardrails: Out of Scope / Non-Goals (Not Required for Human Review)</summary>

- {{adjacent_feature_later_ticket_or_non_goal_the_agent_must_not_build}}

</details>

## Usage

```text
# Annotated happy path + key observable failure path in target language (or `diff` for Before / After changes)
```

## Sketch & Data

> Optional Mermaid diagram: include only when warranted by >= 3 collaborating components, non-linear states, or 3+ domain models (omit redundant linear flows).

```text
# Core types / methods: 1-line responsibility comment + explicit `Input -> Output` (or raised error) per public/core method (no bodies or private helpers)
```

### Concrete Data Trace

```text
# 8–15 lines tracing ONE real, concrete example end-to-end with actual values (never abstract `<input>` placeholders)
```

<details>
<summary>Agent Guardrails: Detailed Schemas, Templates & File Layouts (Not Required for Human Review)</summary>

```text
# Exact JSON/YAML payload examples, prompt templates, and directory layouts needed for deterministic implementation
```

</details>

## Rules & Edge Cases

### Core Invariants (Max 3–5)

- {{unconditional_system_law_that_must_never_be_violated}}

### Product-Decision Edge Cases

| Scenario / Condition | Expected Behavior |
| --- | --- |
| {{externally_observable_edge_case}} | {{atomic_expected_behavior}} |

> If none exist beyond the spec, replace the table with: `None — all externally observable edge cases are already locked by the spec.`

<details>
<summary>Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist (Not Required for Human Review)</summary>

- [ ] {{internal_defensive_edge_case_such_as_atomic_write_cleanup_or_malformed_input_guard}}

</details>

## Trade-offs

> [!IMPORTANT]
> Optional: critical irreversible or high-risk invariant (remove if not needed).

| Decision | Chosen | Alternative | Rationale / Cost |
| --- | --- | --- | --- |
| {{one_way_door_decision_from_4_item_whitelist}} | {{chosen_option}} | {{alternative_option}} | {{why_and_tradeoff}} |

- `Assumption: Defaulted to <Choice A> over <Choice B>; if wrong, consequence is <Concrete Impact>.`

> If no One-Way Door trade-offs or pre-assumptions exist, replace the table/bullets above with: `None — all decisions in this slice are reversible and fully specified.`

<details>
<summary>Agent Guardrails: Reversible / Local Implementation Choices (Not Required for Human Review)</summary>

- {{tactical_reversible_engineering_choice_outside_the_one_way_door_whitelist}}

</details>
