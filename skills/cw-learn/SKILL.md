---
name: cw-learn
description: Standalone Comprehension Workflow Learn skill. Evolve reusable personal preferences across design, build, and walkthrough in ~/.config/cw/learnings/{design,build,walkthrough}.md (or $CW_LEARNINGS_DIR) with conflict guardrails, anti-bloat evolution, and explicit human Diff approval.
---

# `cw-learn` — Standalone Personal Learnings Skill

Evolve a developer's reusable personal preferences across the three CW phases (`design`, `build`, `walkthrough`) stored as flat Markdown files under `~/.config/cw/learnings/{design,build,walkthrough}.md` (or `$CW_LEARNINGS_DIR/{design,build,walkthrough}.md` when `CW_LEARNINGS_DIR` is set). Changes take effect immediately on the very next turn after being saved.

## 1. Personal vs. Project / One-Off Filter

Before proposing any edit, evaluate whether the feedback is a **reusable personal preference**:
- **Keep**: Cross-project habits about design presentation, structure, readability priorities, or walkthrough explanation style.
- **Reject**: One-off business logic corrections, repository-specific engineering rules, or preferences already covered. If nothing is worth saving, explain why cleanly and stop without writing.

## 2. Five-Level Conflict Priority & Immutable Skeleton Guardrails

Apply instructions in strict priority order:
1. **Immutable Workflow Skeleton & Hard Gates** (highest)
2. **Human-Approved Design Contracts**
3. **Project Engineering Constraints**
4. **Personal Learnings** (`~/.config/cw/learnings/*.md`)
5. **Default Stylistic Guidance** (lowest)

Before proposing any learning, self-check against immutable workflow invariants:
- **Refuse & Explain** any rule that weakens hard gates (e.g., skipping tests, bypassing `design.md` SHA-256 or `git HEAD` verification, allowing `cw-walkthrough` to edit workspace files, or removing the 5 mandatory top-level design sections).
- **Allow Safe Micro-Tuning** that stays within the skeleton (e.g., adding optional design subsections such as `## Design Patterns`, elevating security/architecture `Agent Guardrails` into visible human prose, or prioritizing plain readability over terse idiomatic shorthand during `cw-build`).

## 3. Anti-Bloat Evolution (5 Operations)

Always read the current phase file first via `learning_store.mjs`:

```sh
node "/path/to/cw-learn/scripts/learning_store.mjs" read --phase <design|build|walkthrough>
```

Check existing entries for overlap or contradiction and make the smallest clean edit using one of the 5 lifecycle operations:
- `add`: append a concise new preference.
- `clarify`: tighten ambiguous wording on an existing rule.
- `replace`: supersede an outdated rule with a sharper one.
- `consolidate`: merge overlapping rules into one crisp bullet to prevent bloat.
- `retire`: remove a rule the developer no longer wants.

## 4. Explicit Human Authorization Gate (Never Write Silently)

Silence, Design Approval, accepting a Refine, or passing tests supply **zero** authorization to edit learnings.

1. Show the developer the target file path, operation, reason, and the exact **Proposed Diff** in chat.
2. Offer **Accept**, **Edit**, or **Decline**.
3. **Only after explicit human `Accept`**, apply the exact shown Markdown atomically using the `sha256` from `read` (or `none` if `exists: false`):

```sh
node "/path/to/cw-learn/scripts/learning_store.mjs" apply --phase <design|build|walkthrough> --before-sha256 <sha256|none> <<'EOF'
<full updated Markdown>
EOF
```

- On concurrent-modification `exit 1`, re-run `read`, reconcile the diff, and obtain fresh approval before retrying.
- Once applied, immediately honor the updated learning on the next turn (e.g., regenerating a draft or adjusting walkthrough/build style if requested).
