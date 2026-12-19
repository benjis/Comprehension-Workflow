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
# Annotated happy path + key observable failure path in target language (with rendered CLI output when applicable)
```

## Sketch & Data

```text
# Core Domain & Collaboration Skeleton (present BEFORE any diagram; no method bodies or premature private helpers)
# For each public/core method:
#   Responsibility: <1-line responsibility>
#   Input: <semantic meaning> — e.g., <concrete domain-realistic value>
#   Output: <semantic meaning or raised error> — e.g., <concrete domain-realistic value>
```

### Existing Touchpoints & Dependencies

- **Existing repo code modified/called**: {{list_existing_files_or_modules}}
- **External services / APIs / state files**: {{list_external_dependencies}}

> If completely greenfield with no existing code touchpoints or external dependencies, replace the bullets above with: `None — greenfield`

> Optional Mermaid diagram *(after the skeleton)*: include only when warranted by >= 3 collaborating components, non-linear states, or 3+ domain models. In `flowchart` and `stateDiagram-v2`, use prefixed `snake_case` IDs and double-quoted labels for special characters.

<details>
<summary>Agent Guardrails: Detailed Schemas, Templates & File Layouts (Not Required for Human Review)</summary>

```text
# Exact payload schemas, templates, and directory layouts needed for deterministic implementation
```

</details>

## Rules & Edge Cases

### Core Invariants (Max 3–5)

- {{unconditional_system_law_that_must_never_be_violated}}

### Product-Decision Edge Cases

| Scenario / Condition | Expected Behavior |
| --- | --- |
| {{edge_case_passing_reasonable_disagreement_test_and_not_in_usage}} | {{atomic_expected_behavior}} |

> If none exist beyond the spec, replace the table with: `None — all externally observable edge cases are already locked by the spec.`

> Conditional **Security / Permission Boundaries**: only if this slice touches auth, credentials, data privacy, or privilege boundaries, document the explicit access/trust contract visibly right here in `## Rules & Edge Cases` (never buried inside `Agent Guardrails`). Remove this hint when inapplicable.

<details>
<summary>Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist (Not Required for Human Review)</summary>

- [ ] {{required_input_fail_fast_malformed_syntax_optional_fallback_or_resource_safety_check}}

</details>

## Assumptions & Trade-offs

### Assumptions

| Assumption (Defaulted To) | Alternative Considered | Impact if Wrong |
| --- | --- | --- |
| {{prerequisite_choice_defaulted_to}} | {{alternative_considered}} | {{concrete_impact_if_wrong}} |

> If every prerequisite is locked by the spec, replace the table with: `None — all prerequisites are explicitly locked by the spec.`

### One-Way Door Trade-offs

> [!IMPORTANT]
> Optional: critical irreversible or high-risk decision (remove if not needed).
> Conditional **Migration / Rollback**: if this slice introduces breaking data/schema changes or irreversible state mutations, include a concrete migration and rollback path here. Remove this hint when inapplicable.

| Decision | Chosen | Alternative | Rationale / Cost |
| --- | --- | --- | --- |
| {{one_way_door_decision_from_4_item_whitelist}} | {{chosen_option}} | {{alternative_option}} | {{why_and_tradeoff}} |

> If no One-Way Door trade-offs exist, replace the table with: `None — all decisions in this slice are reversible and fully specified.`

<details>
<summary>Agent Guardrails: Reversible / Local Implementation Choices (Not Required for Human Review)</summary>

- {{tactical_reversible_engineering_choice_outside_the_one_way_door_whitelist}}

</details>
