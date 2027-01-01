import { execFileSync, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { isTestFilePath, parseBlastRadiusSection } from "../../src/cw-build/check_blast_radius.mts";

const CHECK_BLAST_SCRIPT = path.resolve("skills/cw-build/scripts/check_blast_radius.mjs");

const tempDirs: string[] = [];

function sha256(content: string | Buffer): string {
  return crypto.createHash("sha256").update(content).digest("hex");
}

function runGit(cwd: string, args: string[]): string {
  return execFileSync("git", args, {
    cwd,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  }).trim();
}

function setupRepoWithDesign(designMarkdown: string) {
  const projectRoot = fs.mkdtempSync(path.join(os.tmpdir(), "cw-build-blast-"));
  tempDirs.push(projectRoot);
  runGit(projectRoot, ["init", "-b", "main"]);
  runGit(projectRoot, ["config", "user.email", "test@example.com"]);
  runGit(projectRoot, ["config", "user.name", "Test User"]);

  fs.mkdirSync(path.join(projectRoot, "src"), { recursive: true });
  fs.writeFileSync(path.join(projectRoot, "src", "existing.mts"), "export const a = 1;\n", "utf8");
  fs.writeFileSync(path.join(projectRoot, "src", "legacy.mts"), "export const old = 1;\n", "utf8");
  fs.writeFileSync(path.join(projectRoot, "package.json"), '{"name":"demo"}\n', "utf8");
  runGit(projectRoot, ["add", "."]);
  runGit(projectRoot, ["commit", "-m", "base"]);
  const baseCommit = runGit(projectRoot, ["rev-parse", "HEAD"]);

  const sliceDir = path.join(projectRoot, ".cw", "slices", "demo-slice");
  fs.mkdirSync(sliceDir, { recursive: true });
  const designPath = path.join(sliceDir, "design.md");
  fs.writeFileSync(designPath, designMarkdown, "utf8");

  const statePath = path.join(projectRoot, ".cw", "state.json");
  const state = {
    schema_version: 1,
    active_slice: "demo-slice",
    slices: {
      "demo-slice": {
        slice_id: "demo-slice",
        title: "Demo Slice",
        status: "implementing",
        design: {
          path: ".cw/slices/demo-slice/design.md",
          sha256: sha256(designMarkdown),
          revision: 1,
          approved_at: "2026-12-23T00:00:00.000Z",
          human_response: "Approved",
        },
        build: {
          base_commit: baseCommit,
        },
      },
    },
  };
  fs.writeFileSync(statePath, `${JSON.stringify(state, null, 2)}\n`, "utf8");

  return { projectRoot, designPath, baseCommit };
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("parseBlastRadiusSection (unit)", () => {
  it("extracts paths from Touch / Modify and Prune / Retire under ### Blast Radius", () => {
    const markdown = `# Demo

## Architecture & Data

### Blast Radius

- **Touch / Modify**
  - \`src/cw-build/verify_build_design.mts\` — update rules.
  - \`test/cw-build/*\` — update tests.
- **Prune / Retire**
  - \`src/legacy.mts\` — delete obsolete helper.
`;
    const parsed = parseBlastRadiusSection(markdown);
    expect(parsed.isGreenfield).toBe(false);
    expect(parsed.declared).toEqual([
      "src/cw-build/verify_build_design.mts",
      "test/cw-build/*",
      "src/legacy.mts",
    ]);
  });

  it("detects English and Chinese greenfield escape hatches", () => {
    const enMarkdown =
      "### Blast Radius\n\nNone — greenfield module with no edits to existing files.\n";
    expect(parseBlastRadiusSection(enMarkdown)).toEqual({ isGreenfield: true, declared: [] });

    const zhMarkdown = "### 影响范围\n\n无 — 全新独立模块，不修改现有仓库文件。\n";
    expect(parseBlastRadiusSection(zhMarkdown)).toEqual({ isGreenfield: true, declared: [] });
  });

  it("ignores headings and backticks inside fenced code blocks and stops before Agent Guardrails", () => {
    const markdown = `## Usage

\`\`\`md
### Blast Radius
- \`fake/from-code-block.ts\`
\`\`\`

## Architecture & Data

### Blast Radius

- **Touch / Modify**
  - \`./src/existing.mts\` — real target.

<details>
<summary>Agent Guardrails: Mechanical Details & File Layouts (Not Required for Human Review)</summary>

- \`src/ignored-guardrail.mts\`

</details>
`;
    const parsed = parseBlastRadiusSection(markdown);
    expect(parsed.isGreenfield).toBe(false);
    expect(parsed.declared).toEqual(["src/existing.mts"]);
  });

  it("extracts common root extensionless filenames such as Dockerfile, Makefile, and LICENSE", () => {
    const markdown = `## Architecture & Data

### Blast Radius

- 🟡 **Modified**
  - \`Dockerfile\` — update runtime base image.
  - \`Makefile\` — add check target.
  - \`LICENSE\` — update year.
  - \`src/existing.mts\` — mentions \`notAFileToken\` in description.
`;
    const parsed = parseBlastRadiusSection(markdown);
    expect(parsed.isGreenfield).toBe(false);
    expect(parsed.declared).toEqual(["Dockerfile", "Makefile", "LICENSE", "src/existing.mts"]);
  });
});

describe("isTestFilePath (unit)", () => {
  it("identifies cross-language pure test directories and standard test filename patterns", () => {
    expect(isTestFilePath("test/cw-build/check_blast_radius.test.mts")).toBe(true);
    expect(isTestFilePath("tests/unit/auth.py")).toBe(true);
    expect(isTestFilePath("src/__tests__/helper.ts")).toBe(true);
    expect(isTestFilePath("src/foo.test.mts")).toBe(true);
    expect(isTestFilePath("src/bar.spec.tsx")).toBe(true);
    expect(isTestFilePath("pkg/auth_test.go")).toBe(true);
    expect(isTestFilePath("spec/user_spec.rb")).toBe(true);
    expect(isTestFilePath("scripts/test_cli.sh")).toBe(true);
    expect(isTestFilePath("./test/nested/case.ts")).toBe(true);
    expect(isTestFilePath("src\\__tests__\\win.ts")).toBe(true);
  });

  it("conservatively treats ambiguous names, configs, and spec docs as non-test files", () => {
    expect(isTestFilePath("src/contest.mts")).toBe(false);
    expect(isTestFilePath("src/latest.ts")).toBe(false);
    expect(isTestFilePath("vitest.config.ts")).toBe(false);
    expect(isTestFilePath("src/testHelper.mts")).toBe(false);
    expect(isTestFilePath("specs/openapi.yaml")).toBe(false);
    expect(isTestFilePath("docs/spec/api.md")).toBe(false);
    expect(isTestFilePath("package.json")).toBe(false);
  });
});

describe("check_blast_radius.mjs (CLI acceptance)", () => {
  it("exits 0 with pure JSON on stdout when all modified, added, and deleted files match Blast Radius (exact, wildcard, dir prefix)", () => {
    const design = `# Demo

## Architecture & Data

### Blast Radius

- **Touch / Modify**
  - \`src/existing.mts\` — update export.
  - \`src/new/*.mts\` — add module.
  - \`docs/\` — add docs.
- **Prune / Retire**
  - \`src/legacy.mts\` — delete legacy file.
`;
    const { projectRoot, designPath } = setupRepoWithDesign(design);

    fs.writeFileSync(
      path.join(projectRoot, "src", "existing.mts"),
      "export const a = 2;\n",
      "utf8",
    );
    fs.mkdirSync(path.join(projectRoot, "src", "new"), { recursive: true });
    fs.writeFileSync(
      path.join(projectRoot, "src", "new", "helper.mts"),
      "export const h = 1;\n",
      "utf8",
    );
    fs.mkdirSync(path.join(projectRoot, "docs"), { recursive: true });
    fs.writeFileSync(path.join(projectRoot, "docs", "note.md"), "# Note\n", "utf8");
    fs.rmSync(path.join(projectRoot, "src", "legacy.mts"));
    runGit(projectRoot, ["add", "-A"]);
    runGit(projectRoot, ["commit", "-m", "in-bounds changes"]);

    const proc = spawnSync(process.execPath, [CHECK_BLAST_SCRIPT, designPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    expect(proc.stderr).toBe("");

    const report = JSON.parse(proc.stdout);
    expect(report.is_greenfield).toBe(false);
    expect(report.modified).toEqual(["src/existing.mts"]);
    expect(report.added).toEqual(["docs/note.md", "src/new/helper.mts"]);
    expect(report.deleted).toEqual(["src/legacy.mts"]);
    expect(report.out_of_bounds).toEqual([]);
    expect(report.test_out_of_bounds).toEqual([]);
  });

  it("exits 1 with pure JSON on stdout and human warning on stderr when out-of-bounds files exist", () => {
    const design = `# Demo

## Architecture & Data

### Blast Radius

- **Touch / Modify**
  - \`src/existing.mts\` — update export.
`;
    const { projectRoot, designPath } = setupRepoWithDesign(design);

    fs.writeFileSync(
      path.join(projectRoot, "src", "existing.mts"),
      "export const a = 2;\n",
      "utf8",
    );
    fs.writeFileSync(
      path.join(projectRoot, "package.json"),
      '{"name":"demo","version":"2.0.0"}\n',
      "utf8",
    );
    runGit(projectRoot, ["add", "-A"]);
    runGit(projectRoot, ["commit", "-m", "touch out of bounds"]);

    const proc = spawnSync(process.execPath, [CHECK_BLAST_SCRIPT, designPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(1);
    expect(proc.stderr).toContain("[cw-build:blast-radius] OUT OF BOUNDS");
    expect(proc.stderr).toContain("package.json");

    const report = JSON.parse(proc.stdout);
    expect(report.is_greenfield).toBe(false);
    expect(report.modified).toEqual(["package.json", "src/existing.mts"]);
    expect(report.out_of_bounds).toEqual(["package.json"]);
    expect(report.test_out_of_bounds).toEqual([]);
  });

  it("exits 0 with soft warning on stderr and test_out_of_bounds when only undeclared test files changed", () => {
    const design = `# Demo

## Architecture & Data

### Blast Radius

- **Touch / Modify**
  - \`src/existing.mts\` — update export.
`;
    const { projectRoot, designPath } = setupRepoWithDesign(design);

    fs.writeFileSync(
      path.join(projectRoot, "src", "existing.mts"),
      "export const a = 2;\n",
      "utf8",
    );
    fs.mkdirSync(path.join(projectRoot, "test"), { recursive: true });
    fs.writeFileSync(
      path.join(projectRoot, "test", "existing_edge.test.mts"),
      "export const t = 1;\n",
      "utf8",
    );
    runGit(projectRoot, ["add", "-A"]);
    runGit(projectRoot, ["commit", "-m", "add undeclared test"]);

    const proc = spawnSync(process.execPath, [CHECK_BLAST_SCRIPT, designPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    expect(proc.stderr).toContain("[cw-build:blast-radius] TEST OUT OF BOUNDS (soft warning");
    expect(proc.stderr).toContain("test/existing_edge.test.mts");
    expect(proc.stderr).not.toContain("] OUT OF BOUNDS");

    const report = JSON.parse(proc.stdout);
    expect(report.out_of_bounds).toEqual([]);
    expect(report.test_out_of_bounds).toEqual(["test/existing_edge.test.mts"]);
  });

  it("exits 1 when both undeclared production and undeclared test files changed, reporting both lists", () => {
    const design = `# Demo

## Architecture & Data

### Blast Radius

- **Touch / Modify**
  - \`src/existing.mts\` — update export.
`;
    const { projectRoot, designPath } = setupRepoWithDesign(design);

    fs.writeFileSync(
      path.join(projectRoot, "package.json"),
      '{"name":"demo","version":"2.0.0"}\n',
      "utf8",
    );
    fs.mkdirSync(path.join(projectRoot, "test"), { recursive: true });
    fs.writeFileSync(
      path.join(projectRoot, "test", "extra.test.mts"),
      "export const t = 1;\n",
      "utf8",
    );
    fs.mkdirSync(path.join(projectRoot, "specs"), { recursive: true });
    fs.writeFileSync(path.join(projectRoot, "specs", "openapi.yaml"), "openapi: 3.1.0\n", "utf8");
    runGit(projectRoot, ["add", "-A"]);
    runGit(projectRoot, ["commit", "-m", "mixed out of bounds"]);

    const proc = spawnSync(process.execPath, [CHECK_BLAST_SCRIPT, designPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(1);
    expect(proc.stderr).toContain("[cw-build:blast-radius] OUT OF BOUNDS");
    expect(proc.stderr).toContain("package.json");
    expect(proc.stderr).toContain("specs/openapi.yaml");
    expect(proc.stderr).toContain("[cw-build:blast-radius] TEST OUT OF BOUNDS (soft warning");
    expect(proc.stderr).toContain("test/extra.test.mts");

    const report = JSON.parse(proc.stdout);
    expect(report.out_of_bounds).toEqual(["package.json", "specs/openapi.yaml"]);
    expect(report.test_out_of_bounds).toEqual(["test/extra.test.mts"]);
  });

  it("skips out-of-bounds blocking for greenfield designs while still listing actual changed files", () => {
    const design = `# Demo

## Architecture & Data

### Blast Radius

None — greenfield module with no edits to existing files.
`;
    const { projectRoot, designPath } = setupRepoWithDesign(design);

    fs.writeFileSync(
      path.join(projectRoot, "src", "brand_new.mts"),
      "export const x = 1;\n",
      "utf8",
    );
    runGit(projectRoot, ["add", "-A"]);
    runGit(projectRoot, ["commit", "-m", "greenfield"]);

    const proc = spawnSync(process.execPath, [CHECK_BLAST_SCRIPT, designPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    expect(proc.stderr).toBe("");

    const report = JSON.parse(proc.stdout);
    expect(report.is_greenfield).toBe(true);
    expect(report.added).toEqual(["src/brand_new.mts"]);
    expect(report.out_of_bounds).toEqual([]);
    expect(report.test_out_of_bounds).toEqual([]);
  });

  it("classifies git renames independently for production vs test paths", () => {
    const design = `# Demo

## Architecture & Data

### Blast Radius

- **Touch / Modify**
  - \`src/existing.mts\` — keep.
- **Prune / Retire**
  - \`src/legacy.mts\` — retired name.
`;
    const { projectRoot, designPath } = setupRepoWithDesign(design);

    fs.mkdirSync(path.join(projectRoot, "test"), { recursive: true });
    runGit(projectRoot, ["mv", "src/legacy.mts", "test/legacy.test.mts"]);
    runGit(projectRoot, ["commit", "-m", "rename legacy to test"]);

    const proc = spawnSync(process.execPath, [CHECK_BLAST_SCRIPT, designPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    const report = JSON.parse(proc.stdout);
    expect(report.deleted).toEqual(["src/legacy.mts"]);
    expect(report.added).toEqual(["test/legacy.test.mts"]);
    expect(report.out_of_bounds).toEqual([]);
    expect(report.test_out_of_bounds).toEqual(["test/legacy.test.mts"]);
  });

  it("classifies git renames into deleted old path and added new path and checks both against Blast Radius", () => {
    const design = `# Demo

## Architecture & Data

### Blast Radius

- **Touch / Modify**
  - \`src/renamed.mts\` — new name.
- **Prune / Retire**
  - \`src/legacy.mts\` — retired name.
`;
    const { projectRoot, designPath } = setupRepoWithDesign(design);

    runGit(projectRoot, ["mv", "src/legacy.mts", "src/renamed.mts"]);
    runGit(projectRoot, ["commit", "-m", "rename legacy"]);

    const proc = spawnSync(process.execPath, [CHECK_BLAST_SCRIPT, designPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    const report = JSON.parse(proc.stdout);
    expect(report.deleted).toEqual(["src/legacy.mts"]);
    expect(report.added).toEqual(["src/renamed.mts"]);
    expect(report.out_of_bounds).toEqual([]);
  });

  it("blocks greenfield slices from modifying pre-existing files while allowing purely new files", () => {
    const design = `# Demo

## Architecture & Data

### Blast Radius

None — greenfield module with no edits to existing files.
`;
    const { projectRoot, designPath } = setupRepoWithDesign(design);
    fs.writeFileSync(
      path.join(projectRoot, "src", "existing.mts"),
      "export const a = 999;\n",
      "utf8",
    );
    runGit(projectRoot, ["add", "-A"]);
    runGit(projectRoot, ["commit", "-m", "sneak edit on greenfield"]);

    const proc = spawnSync(process.execPath, [CHECK_BLAST_SCRIPT, designPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(1);
    const report = JSON.parse(proc.stdout);
    expect(report.is_greenfield).toBe(true);
    expect(report.out_of_bounds).toEqual(["src/existing.mts"]);
  });

  it("hard-blocks undeclared edits to existing tests, cross-language configs, and custom build.locked_paths", () => {
    const design = `# Demo

## Architecture & Data

### Blast Radius

- 🟡 **Modified**
  - \`src/existing.mts\` — update export.
`;
    const { projectRoot, designPath } = setupRepoWithDesign(design);

    // Seed pre-existing test file, Ruby/Python/Go/Rust configs, and custom locked path BEFORE base_commit
    fs.mkdirSync(path.join(projectRoot, "test"), { recursive: true });
    fs.writeFileSync(path.join(projectRoot, "test", "existing.test.mts"), "export const t = 1;\n");
    fs.writeFileSync(path.join(projectRoot, ".rubocop.yml"), "AllCops:\n  NewCops: enable\n");
    fs.writeFileSync(path.join(projectRoot, "pyproject.toml"), "[tool.pytest]\n");
    fs.writeFileSync(path.join(projectRoot, "custom.lock"), "v1\n");
    runGit(projectRoot, ["add", "-A"]);
    runGit(projectRoot, ["commit", "-m", "seed existing test and configs"]);

    // Update base_commit to include seeded files
    const statePath = path.join(projectRoot, ".cw", "state.json");
    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    state.slices[state.active_slice].build.base_commit = runGit(projectRoot, ["rev-parse", "HEAD"]);
    fs.writeFileSync(statePath, `${JSON.stringify(state, null, 2)}\n`, "utf8");
    fs.writeFileSync(
      path.join(projectRoot, ".cw", "config.yaml"),
      "build:\n  locked_paths:\n    - custom.lock\n",
      "utf8",
    );

    // Now tamper with existing test, Ruby/Python configs, and custom locked path without declaring them
    fs.writeFileSync(path.join(projectRoot, "test", "existing.test.mts"), "export const t = 2;\n");
    fs.writeFileSync(path.join(projectRoot, ".rubocop.yml"), "AllCops:\n  NewCops: disable\n");
    fs.writeFileSync(path.join(projectRoot, "pyproject.toml"), "[tool.pytest]\naddopts = ''\n");
    fs.writeFileSync(path.join(projectRoot, "custom.lock"), "v2\n");
    runGit(projectRoot, ["add", "-A"]);
    runGit(projectRoot, ["commit", "-m", "tamper locked files"]);

    const proc = spawnSync(process.execPath, [CHECK_BLAST_SCRIPT, designPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(1);
    expect(proc.stderr).toContain("[cw-build:blast-radius] LOCKED FILE VIOLATION");
    const report = JSON.parse(proc.stdout);
    expect(report.locked_violations).toEqual([
      ".rubocop.yml",
      "custom.lock",
      "pyproject.toml",
      "test/existing.test.mts",
    ]);
    // Modified existing test is hard-blocked in locked_violations, NOT downgraded to soft test_out_of_bounds
    expect(report.test_out_of_bounds).toEqual([]);
  });

  it("blocks cross-language type/linter escapes in added diff lines without false positives on string/regex literals", () => {
    const design = `# Demo

## Architecture & Data

### Blast Radius

- 🟢 **Added**
  - \`src/safe_rules.mts\` — rule definitions.
  - \`src/bad.ts\` — ts file.
  - \`src/bad.rb\` — rb file.
  - \`src/bad.py\` — py file.
  - \`src/bad.go\` — go file.
  - \`src/bad.rs\` — rs file.
`;
    const { projectRoot, designPath } = setupRepoWithDesign(design);

    // Safe file mimicking check_blast_radius.mts itself (string & regex literals only)
    fs.writeFileSync(
      path.join(projectRoot, "src", "safe_rules.mts"),
      [
        'export const LABELS = ["as any", "as unknown as", "@ts-ignore", "rubocop:disable", "# type: ignore", "//nolint", "#[allow("];',
        "export const REGEX = /\\bas\\s+any\\b/;",
        'export const MSG = "// @ts-expect-error should not trigger inside quotes";',
        "",
      ].join("\n"),
      "utf8",
    );
    runGit(projectRoot, ["add", "-A"]);
    runGit(projectRoot, ["commit", "-m", "add safe rule definitions"]);

    const safeProc = spawnSync(process.execPath, [CHECK_BLAST_SCRIPT, designPath], {
      encoding: "utf8",
    });
    expect(safeProc.status).toBe(0);
    const safeReport = JSON.parse(safeProc.stdout);
    expect(safeReport.type_escape_violations).toEqual([]);

    // Now add real cross-language escapes
    fs.writeFileSync(
      path.join(projectRoot, "src", "bad.ts"),
      "const a = (1 as any);\n// @ts-ignore\nconst b = (2 as unknown as string);\n",
    );
    fs.writeFileSync(
      path.join(projectRoot, "src", "bad.rb"),
      "x = T.unsafe(obj) # rubocop:disable Metrics/AbcSize\n",
    );
    fs.writeFileSync(
      path.join(projectRoot, "src", "bad.py"),
      "x = cast(Any, val)  # type: ignore\ny = 1  # noqa: E501\n",
    );
    fs.writeFileSync(
      path.join(projectRoot, "src", "bad.go"),
      "package main\nfunc f() {} //nolint\n",
    );
    fs.writeFileSync(path.join(projectRoot, "src", "bad.rs"), "#[allow(dead_code)]\nfn f() {}\n");
    runGit(projectRoot, ["add", "-A"]);
    runGit(projectRoot, ["commit", "-m", "add real escapes"]);

    const badProc = spawnSync(process.execPath, [CHECK_BLAST_SCRIPT, designPath], {
      encoding: "utf8",
    });
    expect(badProc.status).toBe(1);
    expect(badProc.stderr).toContain("[cw-build:blast-radius] TYPE/LINTER ESCAPE DETECTED");
    const badReport = JSON.parse(badProc.stdout);
    const rules = badReport.type_escape_violations.map((v: { rule: string }) => v.rule);
    expect(rules).toContain("as any");
    expect(rules).toContain("@ts-ignore");
    expect(rules).toContain("as unknown as");
    expect(rules).toContain("T.unsafe");
    expect(rules).toContain("rubocop:disable");
    expect(rules).toContain("cast(Any");
    expect(rules).toContain("# type: ignore");
    expect(rules).toContain("# noqa");
    expect(rules).toContain("//nolint");
    expect(rules).toContain("#[allow(");
  });
});
