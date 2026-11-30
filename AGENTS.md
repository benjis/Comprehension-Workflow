# Ruby coding standards

- Implement the project in Ruby and write tests with RSpec.
- Run RuboCop for lint checks. Use its safe autocorrections where applicable, fix the remaining offenses by hand, and rerun RuboCop until it reports zero offenses.
- Document main methods with YARD. Use `@param` and `@return` to describe inputs and outputs, including their types. Name built-in Ruby classes such as `String`, `Integer`, `Array`, and `Hash`, or project classes as appropriate. Use Ruby's built-in runtime checks where a method must enforce a type contract.
- Add comments inside methods to explain important logic when the reason for it is hard to infer from the code.
- Prefer plain, idiomatic Ruby. Choose clear names and straightforward control flow. Prioritize readability over cleverness.
- Avoid introducing metaprogramming or design patterns. If either appears necessary, explain why and get approval before using it.

## Releases

- Read `docs/RELEASING.md` if the local guide is available. Use `ruby bin/manage-release --help` to find the release commands. Inspect `VERSION`, the current branch and working tree, local and destination tags, and GitHub release state as applicable.
- Determine whether the user wants preparation or publication. Ask a concise question if that intent, the target version, or the publication destination cannot be determined. An explicit request to publish authorizes the documented publication steps.
- Use the documented release commands. Stop on failed validation, preserve existing tags and releases, and avoid destructive Git operations.
- Report the final state, including any remaining recovery step and the verified tag and release URLs when available.

# Comprehension Workflow

- Load the [Comprehension Workflow Skill](.agents/skills/comprehension-workflow/SKILL.md) to start or resume a selected Implementation Slice.
- Write designs, reviews, and developer-facing summaries in natural, easy-to-understand language. Explain important design choices with a concrete Before → Design Choice → After example.

## Local artifacts and test fixtures

- For the current MVP, generated workflow records under `.comprehension-workflow/` are persistent local data. Keep them Git-ignored and never commit them. Git-based artifact sharing is deferred.
- Never use actual workflow history as an automated test dependency or assume it exists in another checkout or an installed release.
- Tests that need workflow records must create them in isolated temporary projects or use self-contained, version-controlled test fixtures under `spec/fixtures/`. Synthetic fixtures are test source data and must be independent of the developer's active workflow state.
- Preserve existing local workflow history when working on test isolation. Do not delete, rewrite, relocate, or commit it.
