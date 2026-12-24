# Releasing Comprehension Workflow (`v0.7.0+`)

Pure Node.js release runbook for maintainers and coding agents. Every step uses standard `npm`, `git`, and `gh` commands — zero Ruby or external release scripts.

---

## Pre-Release Dogfooding (Dev Builds)

Before cutting a release, install your local checkout into a real test project with a non-conflicting prefix (default `cw-dev-`):

```bash
npm run dev:install -- /path/to/test-project
# Target OpenCode (.opencode/skills) or Claude (.claude/skills) instead of .agents/skills:
npm run dev:install -- /path/to/test-project --target opencode
# Or skip rebuilding if dist scripts are already up to date:
npm run dev:install -- /path/to/test-project --skip-build
# Remove dev skills when finished:
npm run dev:uninstall -- /path/to/test-project
```

---

## 1. Pre-Flight Checks

Run all checks from a clean working tree on the release branch:

```bash
npm ci
npm run check                  # build -> typecheck -> biome lint -> vitest
git diff --exit-code skills/   # verify committed .mjs scripts match .mts sources
npm pack --dry-run             # inspect exact npm tarball contents (skills/, lib/, cordis.patch.yml, READMEs, LICENSE.md)
```

Verify that `npm pack --dry-run` contains **no** `src/`, `test/`, `scripts/`, `.cw/`, or `.DS_Store` files.

---

## 2. Version Bump & Changelog

1. Update `"version"` in `package.json` (e.g., `"0.7.1"` → `"0.7.2"`).
2. Sync `package-lock.json` and all multi-agent plugin manifests (`.claude-plugin/*`, `.codex-plugin/plugin.json`):
   ```bash
   npm install --package-lock-only
   npm run sync:manifests
   ```
3. Finalize the top section of `CHANGELOG.md` (`## [X.Y.Z]`) with release date, highlights, and any breaking changes.
4. Re-run `npm run check` (which includes `check:manifests` and Vitest manifest contract tests) and commit the release prep:
   ```bash
   git add package.json package-lock.json .claude-plugin/ .codex-plugin/ .agents/plugins/ CHANGELOG.md README.md README.zh-CN.md
   git commit -m "Release vX.Y.Z"
   ```

---

## 3. Git Merge, Tag & Push

Only perform these steps after explicit maintainer confirmation:

```bash
git checkout main
git merge --ff-only <release-branch>   # or standard merge commit if needed
git tag -a vX.Y.Z -m "Release vX.Y.Z"
git push origin main --follow-tags
```

---

## 4. GitHub Release & npm Publish

1. Create the GitHub Release using the `CHANGELOG.md` entry for `vX.Y.Z`:
   ```bash
   gh release create vX.Y.Z --title "vX.Y.Z" --notes-file <extracted-notes.md>
   ```
2. Publish `dsh-comprehension-workflow` to npm:
   ```bash
   npm publish --access public
   ```
   *(For pre-releases like `0.7.0-dev1`, publish with `--tag next`: `npm publish --access public --tag next`.)*
3. Smoke-test installation from the published tag:
   ```bash
   npx skills add benjis/Comprehension-Workflow@vX.Y.Z --skill cw-design cw-build cw-walkthrough cw-prefs
   ```
