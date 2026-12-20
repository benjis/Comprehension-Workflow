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
# Annotated happy path + key observable failure path in target language (include rendered CLI output for CLI slices)
```

## Architecture & Data

```text
# Core Domain & Collaboration Skeleton (present BEFORE any diagram; no method bodies or premature private helpers)
# For each public/core method:
#   Responsibility: <1-line responsibility>
#   Input: <semantic meaning> — e.g., <concrete domain-realistic value>
#   Output: <semantic meaning or raised error> — e.g., <concrete domain-realistic value>
```

### Blast Radius

- {{existing_repo_file_module_config_or_external_service_touched_or_called}}

> For a completely isolated greenfield module, replace the list with: `None — greenfield module with no edits to existing files.` (or in Chinese: `无 — 全新独立模块，不修改现有仓库文件。`)

<details>
<summary>Agent Guardrails: Detailed Schemas, Templates & File Layouts (Not Required for Human Review)</summary>

```text
# Exact payload schemas, templates, and directory layouts needed for deterministic implementation
```

</details>

## Rules & Edge Cases

### Core Rules

- {{unconditional_system_law_that_must_never_be_violated}}

### Product Edge Cases

| Scenario / Condition | Expected Behavior |
| --- | --- |
| {{edge_case_passing_reasonable_disagreement_test_and_not_in_usage}} | {{atomic_expected_behavior}} |

> If none exist beyond the spec, replace the table with: `None — all externally observable edge cases are already locked by the spec.`

<!-- Conditional: include `### Security & Permissions` (or `### 安全与权限`) HERE in visible prose ONLY when the slice involves auth, credentials, privacy, or permission boundaries. Never hide security boundaries inside Agent Guardrails. Omit when not applicable. -->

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

### Irreversible Trade-offs

> [!IMPORTANT]
> Optional: highlight critical irreversible or high-risk decisions (remove if not needed).

| Decision | Chosen | Alternative | Rationale / Cost |
| --- | --- | --- | --- |
| {{irreversible_tradeoff_from_4_item_whitelist}} | {{chosen_option}} | {{alternative_option}} | {{why_and_tradeoff}} |

> If none exist, replace the table with: `None — all decisions in this slice are reversible and fully specified.`

<!-- Conditional: include `### Migration & Rollback` (or `### 迁移与回滚`) HERE in visible prose ONLY when the slice involves destructive data/schema changes or irreversible state modifications. Omit when not applicable. -->

<details>
<summary>Agent Guardrails: Reversible / Local Implementation Choices (Not Required for Human Review)</summary>

- {{tactical_reversible_engineering_choice_outside_the_irreversible_whitelist}}

</details>
