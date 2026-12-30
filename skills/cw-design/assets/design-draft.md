# {{slice_title}}

## Goal & Scope

{{two_or_three_sentences_on_what_this_slice_delivers}}

<details>
<summary>Extracted Requirements (R1..Rn)</summary>

- **R1**: {{business_requirement_from_upstream_ticket_or_user}}

</details>

<details>
<summary>Agent Guardrails: Out of Scope / Non-Goals (Not Required for Human Review)</summary>

- {{adjacent_feature_later_ticket_or_non_goal_the_agent_must_not_build}}

</details>

## Usage

```text
# Code / API / CLI call contracts only (happy path + key failure path; include rendered CLI output for CLI slices)
# For pure visual/styling slices with no code call interface, replace this block with: N/A — ...
```

<!-- Conditional (CLI slices): when introducing CLI subcommands or flags/options, include a compact table here (Option / Argument | Purpose | Default — Chinese: 参数 | 作用 | 默认值). Omit for non-CLI slices. -->
<!-- Conditional (UI/CLI presentation slices): include `### Visual / CLI Theme Contract` (or `### 视觉与 CLI 主题契约`) HERE ONLY when the slice touches UI or CLI visual presentation (semantic roles: success/warn/error/accent/muted, layout/hierarchy, empty/error states, and lightweight visual or ANSI/NO_COLOR verification). Omit for backend-only slices. -->

## Business Rules

> Caution: Core business laws and edge cases below—if anything looks wrong, push back here before continuing.

### Core Rules

| ID | Rule | Requirement |
| --- | --- | --- |
| `[D1]` | {{short_rule_name}} | {{unconditional_system_law_that_must_never_be_violated}} |

### Product Edge Cases

| Scenario / Condition | Expected Behavior |
| --- | --- |
| `[EC1]` {{edge_case_passing_reasonable_disagreement_test_and_not_in_usage}} | {{atomic_expected_behavior}} |

> If none exist beyond the spec, replace the table with: `None — all externally observable edge cases are already locked by the spec.`

<!-- Conditional: include `### Security & Permissions` (or `### 安全与权限`) HERE in visible prose ONLY when the slice involves auth, credentials, privacy, or permission boundaries. Never hide security boundaries inside Agent Guardrails. Omit when not applicable. -->

<details>
<summary>Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist (Not Required for Human Review)</summary>

- [ ] {{required_input_fail_fast_malformed_syntax_optional_fallback_or_resource_safety_check}}

</details>

## Assumptions & Trade-offs

> Caution: Review these defaults and irreversible choices first—if you disagree, stop and push back before reading Architecture.

### Assumptions

| Assumption (Defaulted To) | Alternative Considered | Impact if Wrong |
| --- | --- | --- |
| `[T1]` {{prerequisite_choice_defaulted_to}} | {{alternative_considered}} | {{concrete_impact_if_wrong}} |

> If every prerequisite is locked by the spec, replace the table with: `None — all prerequisites are explicitly locked by the spec.`

### Irreversible Trade-offs

> [!IMPORTANT]
> Optional: highlight critical irreversible or high-risk decisions (remove if not needed).

| Decision | Chosen | Alternative | Rationale / Cost |
| --- | --- | --- | --- |
| `[T2]` {{irreversible_tradeoff_from_4_item_whitelist}} | {{chosen_option}} | {{alternative_option}} | {{why_and_tradeoff}} |

> If none exist, replace the table with: `None — all decisions in this slice are reversible and fully specified.`

<!-- Conditional: include `### Migration & Rollback` (or `### 迁移与回滚`) HERE in visible prose ONLY when the slice involves destructive data/schema changes or irreversible state modifications. Omit when not applicable. -->

## Architecture & Data

```text
# Core Domain & Collaboration Skeleton (no single-caller abstractions or speculative knobs; declarative slices show only actually modified code signatures)
# For each new data class / struct / record:
#   Responsibility: <1-line description of which stage's data this represents>
# For each public/core method:
#   Responsibility: <1-line responsibility>
#   Input: <semantic meaning> — e.g., <concrete domain-realistic value>
#   Output: <semantic meaning or raised error> — e.g., <concrete domain-realistic value>
```

### Blast Radius

- 🟢 **Added** *(omit if none)*
  - `{{new_file_or_module_to_create}}` — {{brief_reason}}
- 🟡 **Modified** *(omit if none)*
  - `{{existing_repo_file_module_config_or_external_service_touched_or_called}}` — {{brief_reason}}
- 🔴 **Deleted** *(omit if none)*
  - `{{superseded_file_dead_helper_or_redundant_branch_to_remove}}` — {{brief_reason}}

> For a completely isolated greenfield module, replace the list with: `None — greenfield module with no edits to existing files.` (or in Chinese: `无 — 全新独立模块，不修改现有仓库文件。`)

<details>
<summary>Agent Guardrails: Mechanical Details & File Layouts (Not Required for Human Review)</summary>

```text
# Exact payload schemas, mechanical details, and directory layouts needed for deterministic implementation
```

</details>
