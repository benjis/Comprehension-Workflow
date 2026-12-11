# Commit Gate

CW requires Git for Implementation, Repair, and Refinement. Every candidate is locked by a `git_commit` on the dedicated slice branch (`feat/implementation/<slice-id>`).

## Branch isolation (`prepare-source`)

Before creating slice records, run `prepare-source [BASE_BRANCH]` to create or switch to `feat/implementation/<slice-id>` in the current repository or worktree (requiring a clean working tree, while ignoring untracked `.agents/` and `.comprehension-workflow/` directories). If the target is not a Git repository, has uncommitted changes, has conflicting records, or has an unclear base branch, stop and report the error to the developer rather than falling back to snapshots.

## One-step test, capture, and commit (`commit-source`)

When ready to deliver or repair, run `commit-source` with a JSON object listing exact slice-owned `paths`, the checked `scope`, a commit `message`, and `test_commands`:

```json
{
  "paths": ["lib/importer.rb", "spec/importer_spec.rb"],
  "scope": ["lib/", "spec/"],
  "message": "Implement contact importer",
  "test_commands": [["bundle", "exec", "rspec", "spec/importer_spec.rb"]]
}
```

In one atomic step, `commit-source`:
1. Verifies the slice branch, prepared Test Plan coverage, and clean staging/scope state.
2. Runs each command in `test_commands` and captures its output and execution fingerprint in memory.
3. Commits only the selected `paths` to `feat/implementation/<slice-id>`.
4. Writes the `.log` and `.run.json` files under `versions/<v>/implementation/<n>/` bound to the new commit SHA (nothing is written if tests or commit fail).
5. Returns `{"source": {...}, "test_runs": [...]}` ready to paste directly into `versions/<v>/implementation/<n>.json`.
