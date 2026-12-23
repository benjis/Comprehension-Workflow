import { execFileSync, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { parseBlastRadiusSection } from "../../src/cw-build/check_blast_radius.mts";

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
});
