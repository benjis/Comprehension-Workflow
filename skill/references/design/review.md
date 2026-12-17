# Design Review

Use plain Markdown review in chat. Follow the [artifact contract](../../../templates/artifact-contract.md#design-and-review) and the [Artifact CLI instructions](../implementation-workflow.md#artifact-cli).

## Presenting a Draft

1. Share the exact file path (`absolute_path` returned by `draft`, e.g., `.../versions/v1/v1.md`) in chat.
2. Highlight the **3–5 most important human-review items** from the visible sections — specifically **Assumptions**, **One-Way Door Trade-offs**, **Core Invariants**, **Product-Decision Edge Cases**, and **Open Decisions** — in 3–5 concise sentences so the developer can decide quickly. Do **not** summarize collapsed `Agent Guardrails` blocks in chat.
3. For a revised draft (`v2` or later), include:
   - The exact unified `diff` output produced by the `diff` CLI command (or the key changed hunks if large).
   - A **3-sentence summary** of what changed and why.
   - The optional `editor_command` (such as `code --diff ...`) returned by `diff`.
4. Tell the developer they can **edit `vN.md` directly on disk** if they want to tweak wording or details, and then reply to **Approve** or give **Feedback**.

## Recording the Human Decision

Offer a simple two-way choice:

- **Approve**: Run `approve` (pass `{"human_response": "..."}` or omit input to approve directly). `approve` automatically re-reads `vN.md` from disk, recomputes its final SHA-256 (capturing any manual edits made by the developer), and locks it as the Approved Design.
  ```sh
  comprehension-artifacts --project PROJECT --slice SLICE approve
  # or with a custom response:
  comprehension-artifacts --project PROJECT --slice SLICE approve - <<< '{"human_response": "Approved"}'
  ```
- **Feedback**: Run `feedback` with `{"feedback": "..."}` (and optional `human_response`). The slice moves to `design / revise` so the next `draft` creates `v(N+1).md`.
  ```sh
  comprehension-artifacts --project PROJECT --slice SLICE feedback - <<< '{"feedback": "Clarify error handling."}'
  ```

Never record an approval or feedback without an explicit human response in chat.

## After Design Approval

1. **Move quietly to Requirement Extraction** by default. Do not interrupt the handoff with unnecessary policy prompts.
2. **Gentle `cw learn` reminder (only when warranted)**: If this review cycle included explicit feedback about writing style, structure, or formatting preferences (for example, "use tables instead of bullet lists" or "keep usage examples in the target language"), add a single brief reminder that `cw learn` can save that preference for future slices. Otherwise, let the developer invoke `cw learn` on demand.
3. If the developer already agreed to a policy update in chat, follow the [shared Personal Policy procedure](../personal-comprehension-policy.md#grow-a-personal-policy) without blocking downstream work.
