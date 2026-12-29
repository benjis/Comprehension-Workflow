import { execFileSync, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import {
  finishBuild,
  inspectNeedsAttentionSection,
  loadPostFinishHooks,
} from "../../src/cw-build/finish_build.mts";
import { parseCwConfigYaml } from "../../src/cw-design/resolve_config.mts";

const FINISH_SCRIPT = path.resolve("skills/cw-build/scripts/finish_build.mjs");

const APPROVED_DESIGN = `# Token Bucket Rate Limiter

## Goal & Scope

Enforce per-API-key request quotas.

## Usage

\`\`\`text
$ rate-limit check
ALLOWED
\`\`\`

## Business Rules

### Core Rules

- Never exceed quota.

### Product Edge Cases

None — locked.

## Assumptions & Trade-offs

### Assumptions

None — locked.

### Irreversible Trade-offs

None — reversible.

## Architecture & Data

\`\`\`ts
export function checkQuota(apiKey: string): boolean;
\`\`\`

### Blast Radius

None — greenfield module.
`;

function buildDesignFor(commit: string): string {
  return `# Token Bucket Rate Limiter — Build Design

- **Approved Design**: \`revision 1\`
- **Source Commit**: \`${commit}\`

## Needs Attention

0 items need attention — all hard gates passed and ready to Finish.

## Structural Delta

None — implementation matches Approved Design (revision 1) with no structural delta.

## Verification & Coverage

Coverage: N/A (no coverage tool configured)

### Core Rules

- ✅ **Quota enforcement**
  - \`rate_limiter.test.mts\`
    - \`enforces per-API-key quota\`

<details>
<summary>Machine-Verified Evidence (Not Required for Human Review)</summary>

- \`npm run test:ts\`: 12 passed, 0 failed

</details>

## Delivered Files

- 🟢 **Added**: \`index.ts\`

## Goal & Scope

Enforce per-API-key request quotas.

## Usage

\`\`\`text
$ rate-limit check
ALLOWED
\`\`\`

## Business Rules

- Never exceed quota.

## Assumptions & Trade-offs

None — reversible.

## Architecture & Data

\`\`\`ts
export function checkQuota(apiKey: string): boolean;
\`\`\`
`;
}

const tempDirs: string[] = [];

function sha256(content: string | Buffer): string {
  return crypto.createHash("sha256").update(content).digest("hex");
}

function setupVerifiedSlice(status = "verified") {
  const projectRoot = fs.mkdtempSync(path.join(os.tmpdir(), "cw-build-finish-"));
  tempDirs.push(projectRoot);
  execFileSync("git", ["init", "-b", "feat/rate-limiter"], { cwd: projectRoot, stdio: "ignore" });
  execFileSync("git", ["config", "user.email", "test@example.com"], {
    cwd: projectRoot,
    stdio: "ignore",
  });
  execFileSync("git", ["config", "user.name", "Test User"], { cwd: projectRoot, stdio: "ignore" });
  fs.writeFileSync(path.join(projectRoot, "index.ts"), "export const v = 1;\n", "utf8");
  execFileSync("git", ["add", "index.ts"], { cwd: projectRoot, stdio: "ignore" });
  execFileSync("git", ["commit", "-m", "implement"], { cwd: projectRoot, stdio: "ignore" });
  const commit = execFileSync("git", ["rev-parse", "HEAD"], {
    cwd: projectRoot,
    encoding: "utf8",
  }).trim();

  const sliceDir = path.join(projectRoot, ".cw", "slices", "rate-limiter");
  fs.mkdirSync(sliceDir, { recursive: true });
  const designPath = path.join(sliceDir, "design.md");
  fs.writeFileSync(designPath, APPROVED_DESIGN, "utf8");
  const buildDesignPath = path.join(sliceDir, "build-design.md");
  fs.writeFileSync(buildDesignPath, buildDesignFor(commit), "utf8");

  const statePath = path.join(projectRoot, ".cw", "state.json");
  fs.writeFileSync(
    statePath,
    `${JSON.stringify(
      {
        schema_version: 1,
        active_slice: "rate-limiter",
        slices: {
          "rate-limiter": {
            slice_id: "rate-limiter",
            title: "Token Bucket Rate Limiter",
            status,
            design: {
              path: ".cw/slices/rate-limiter/design.md",
              sha256: sha256(APPROVED_DESIGN),
              revision: 1,
              approved_at: "2026-12-21T08:25:00.000Z",
              human_response: "Approved",
            },
            build: {
              base_commit: commit,
              branch: "feat/rate-limiter",
              source_commit: commit,
              changed_files: ["index.ts"],
              build_design_path: ".cw/slices/rate-limiter/build-design.md",
              test_commands: ["npm run test:ts"],
              coverage: { tested: 1, gaps: 0 },
              verified_at: "2026-12-21T15:10:00.000Z",
            },
          },
        },
      },
      null,
      2,
    )}\n`,
    "utf8",
  );

  return { projectRoot, buildDesignPath, statePath, commit };
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("finish_build.mjs (CLI acceptance)", () => {
  it("locks completed status, exports docs/designs/<id>.md only with --export-doc, and is idempotent", () => {
    const { projectRoot, buildDesignPath, statePath } = setupVerifiedSlice();

    const first = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
      encoding: "utf8",
    });
    expect(first.status).toBe(0);
    const out1 = JSON.parse(first.stdout);
    expect(out1.status).toBe("completed");
    expect(typeof out1.completed_at).toBe("string");
    expect(out1.exported_doc).toBeUndefined();
    expect(out1.post_finish_hooks).toEqual([]);
    expect(first.stderr).toBe("");
    expect(fs.existsSync(path.join(projectRoot, "docs", "designs", "rate-limiter.md"))).toBe(false);

    const repeat = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
      encoding: "utf8",
    });
    expect(repeat.status).toBe(0);
    expect(JSON.parse(repeat.stdout).completed_at).toBe(out1.completed_at);

    const exported = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath, "--export-doc"], {
      encoding: "utf8",
    });
    expect(exported.status).toBe(0);
    expect(JSON.parse(exported.stdout).exported_doc).toBe("docs/designs/rate-limiter.md");
    expect(
      fs.readFileSync(path.join(projectRoot, "docs", "designs", "rate-limiter.md"), "utf8"),
    ).toBe(fs.readFileSync(buildDesignPath, "utf8"));

    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(state.slices["rate-limiter"].status).toBe("completed");
  });

  it("blocks completion when HEAD drifted after verification (Refine flow)", () => {
    const { projectRoot, buildDesignPath } = setupVerifiedSlice();
    fs.writeFileSync(path.join(projectRoot, "index.ts"), "export const v = 2;\n", "utf8");
    execFileSync("git", ["add", "index.ts"], { cwd: projectRoot, stdio: "ignore" });
    execFileSync("git", ["commit", "-m", "refine"], { cwd: projectRoot, stdio: "ignore" });

    const proc = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(1);
    expect(proc.stderr).toMatch(/source_commit|HEAD/i);
    expect(proc.stderr).toContain("verify_build_design.mjs");
  });

  it("rejects slices that are not yet verified", () => {
    const { buildDesignPath } = setupVerifiedSlice("implementing");
    const proc = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(1);
    expect(proc.stderr).toMatch(/verified/i);
  });

  it("blocks completion when test_commands is missing, empty, whitespace-only, or contains non-strings without mutating state.json", () => {
    const invalidCases: Array<{ label: string; mutate: (state: Record<string, unknown>) => void }> =
      [
        {
          label: "missing build",
          mutate: (state) => {
            const slice = (state.slices as Record<string, Record<string, unknown>>)["rate-limiter"];
            slice.build = undefined;
          },
        },
        {
          label: "missing test_commands",
          mutate: (state) => {
            const slice = (state.slices as Record<string, Record<string, unknown>>)["rate-limiter"];
            const build = slice.build as Record<string, unknown>;
            build.test_commands = undefined;
          },
        },
        {
          label: "empty array",
          mutate: (state) => {
            const slice = (state.slices as Record<string, Record<string, unknown>>)["rate-limiter"];
            (slice.build as Record<string, unknown>).test_commands = [];
          },
        },
        {
          label: "whitespace-only command",
          mutate: (state) => {
            const slice = (state.slices as Record<string, Record<string, unknown>>)["rate-limiter"];
            (slice.build as Record<string, unknown>).test_commands = ["   "];
          },
        },
        {
          label: "non-string element",
          mutate: (state) => {
            const slice = (state.slices as Record<string, Record<string, unknown>>)["rate-limiter"];
            (slice.build as Record<string, unknown>).test_commands = ["npm test", 123];
          },
        },
      ];

    for (const testCase of invalidCases) {
      const { buildDesignPath, statePath } = setupVerifiedSlice("verified");
      const rawBefore = JSON.parse(fs.readFileSync(statePath, "utf8")) as Record<string, unknown>;
      testCase.mutate(rawBefore);
      const serializedBefore = `${JSON.stringify(rawBefore, null, 2)}\n`;
      fs.writeFileSync(statePath, serializedBefore, "utf8");

      const proc = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
        encoding: "utf8",
      });
      expect(proc.status, testCase.label).toBe(1);
      if (testCase.label !== "missing build") {
        expect(proc.stderr, testCase.label).toContain("test_commands");
        expect(proc.stderr, testCase.label).toContain("verify_build_design.mjs");
      }
      expect(fs.readFileSync(statePath, "utf8"), testCase.label).toBe(serializedBefore);
    }
  });

  it("persists completed status first, then runs post_finish hooks in order with CW_* env vars", () => {
    const { projectRoot, buildDesignPath, statePath, commit } = setupVerifiedSlice("verified");
    const hookLogPath = path.join(projectRoot, ".cw", "hook-order.log");
    const configPath = path.join(projectRoot, ".cw", "config.yaml");

    fs.writeFileSync(
      configPath,
      [
        "build:",
        "  post_finish:",
        "    hooks:",
        `      - "node -e \\"const fs=require('fs'); const s=JSON.parse(fs.readFileSync('.cw/state.json','utf8')); fs.appendFileSync('.cw/hook-order.log', '1:' + s.slices[process.env.CW_SLICE_ID].status + ':' + process.env.CW_SLICE_ID + ':' + process.env.CW_SOURCE_COMMIT + ':' + process.env.CW_BUILD_DESIGN_PATH + ':' + (process.env.CW_PROJECT_ROOT === process.cwd()) + '\\\\n');\\""`,
        `      - "node -e \\"require('fs').appendFileSync('.cw/hook-order.log', '2:second\\\\n');\\""`,
      ].join("\n"),
      "utf8",
    );

    const proc = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    expect(proc.stderr).toBe("");

    const out = JSON.parse(proc.stdout);
    expect(out.status).toBe("completed");
    expect(out.post_finish_hooks).toHaveLength(2);
    expect(out.post_finish_hooks[0]).toMatchObject({ ok: true, exit_code: 0 });
    expect(out.post_finish_hooks[1]).toMatchObject({ ok: true, exit_code: 0 });

    const logLines = fs.readFileSync(hookLogPath, "utf8").trim().split("\n");
    expect(logLines).toEqual([
      `1:completed:rate-limiter:${commit}:.cw/slices/rate-limiter/build-design.md:true`,
      "2:second",
    ]);

    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(state.slices["rate-limiter"].status).toBe("completed");
  });

  it("keeps completed status and continues remaining hooks when a hook fails (exit 0 + stderr warning)", () => {
    const { projectRoot, buildDesignPath, statePath } = setupVerifiedSlice("verified");
    const markerPath = path.join(projectRoot, ".cw", "second-ran.txt");

    fs.writeFileSync(
      path.join(projectRoot, ".cw", "config.yaml"),
      [
        "build:",
        "  post_finish:",
        "    hooks:",
        '      - "node -e \\"console.error(\'hook boom\'); process.exit(42);\\""',
        "      - \"node -e \\\"require('fs').writeFileSync('.cw/second-ran.txt', 'ok');\\\"\"",
      ].join("\n"),
      "utf8",
    );

    const proc = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    expect(proc.stderr).toContain("[cw-build:finish] WARNING: post-finish hook #1 failed");
    expect(proc.stderr).toContain("42");

    const out = JSON.parse(proc.stdout);
    expect(out.status).toBe("completed");
    expect(out.post_finish_hooks).toHaveLength(2);
    expect(out.post_finish_hooks[0]).toMatchObject({
      ok: false,
      exit_code: 42,
    });
    expect(out.post_finish_hooks[0].error).toContain("hook boom");
    expect(out.post_finish_hooks[1]).toMatchObject({
      ok: true,
      exit_code: 0,
    });
    expect(fs.readFileSync(markerPath, "utf8")).toBe("ok");

    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(state.slices["rate-limiter"].status).toBe("completed");
  });

  it("allows re-running finish_build.mjs on a completed slice when HEAD only advanced with .cw/ or exported doc commits, but blocks code drift", () => {
    const { projectRoot, buildDesignPath } = setupVerifiedSlice("verified");
    fs.writeFileSync(
      path.join(projectRoot, ".cw", "config.yaml"),
      [
        "build:",
        "  post_finish:",
        "    hooks:",
        '      - "git add .cw/ && git commit -m \\"chore(cw): finish $CW_SLICE_ID\\" || true"',
      ].join("\n"),
      "utf8",
    );

    const first = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
      encoding: "utf8",
    });
    expect(first.status).toBe(0);
    const out1 = JSON.parse(first.stdout);

    const rerunAfterCwCommit = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
      encoding: "utf8",
    });
    expect(rerunAfterCwCommit.status).toBe(0);
    const out2 = JSON.parse(rerunAfterCwCommit.stdout);
    expect(out2.completed_at).toBe(out1.completed_at);
    expect(out2.post_finish_hooks).toHaveLength(1);

    // Code drift on completed slice must still be blocked
    fs.writeFileSync(path.join(projectRoot, "index.ts"), "export const v = 99;\n", "utf8");
    execFileSync("git", ["add", "index.ts"], { cwd: projectRoot, stdio: "ignore" });
    execFileSync("git", ["commit", "-m", "code drift"], { cwd: projectRoot, stdio: "ignore" });

    const drifted = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
      encoding: "utf8",
    });
    expect(drifted.status).toBe(1);
    expect(drifted.stderr).toMatch(/source_commit|HEAD/i);
  });

  it("warns without rolling back completed status when .cw/config.yaml has invalid UTF-8", () => {
    const { projectRoot, buildDesignPath, statePath } = setupVerifiedSlice("verified");
    fs.writeFileSync(path.join(projectRoot, ".cw", "config.yaml"), Buffer.from([0xff, 0xfe, 0xfd]));

    const proc = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    expect(proc.stderr).toContain("[cw-build:finish] WARNING:");

    const out = JSON.parse(proc.stdout);
    expect(out.status).toBe("completed");
    expect(out.post_finish_hooks).toEqual([]);
    expect(typeof out.post_finish_warning).toBe("string");
    expect(out.post_finish_warning.length).toBeGreaterThan(0);

    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(state.slices["rate-limiter"].status).toBe("completed");
  });

  it("treats build.post_finish.hooks: [] as no-op with empty array, no warning, and exit 0", () => {
    const { projectRoot, buildDesignPath, statePath } = setupVerifiedSlice("verified");
    fs.writeFileSync(
      path.join(projectRoot, ".cw", "config.yaml"),
      ["build:", "  post_finish:", "    hooks: []"].join("\n"),
      "utf8",
    );

    const proc = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    expect(proc.stderr).toBe("");

    const out = JSON.parse(proc.stdout);
    expect(out.status).toBe("completed");
    expect(out.post_finish_hooks).toEqual([]);
    expect(out.post_finish_warning).toBeUndefined();

    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(state.slices["rate-limiter"].status).toBe("completed");
  });

  it("auto-finishes with --headless or CW_HEADLESS=1 when Needs Attention is zero and gaps == 0 (EN and ZH)", () => {
    const { buildDesignPath, statePath } = setupVerifiedSlice("verified");
    const procEn = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath, "--headless"], {
      encoding: "utf8",
    });
    expect(procEn.status).toBe(0);
    expect(JSON.parse(procEn.stdout).status).toBe("completed");
    expect(JSON.parse(fs.readFileSync(statePath, "utf8")).slices["rate-limiter"].status).toBe(
      "completed",
    );

    const zhSetup = setupVerifiedSlice("verified");
    const zhBuildDesign = buildDesignFor(zhSetup.commit).replace(
      "## Needs Attention\n\n0 items need attention — all hard gates passed and ready to Finish.",
      "## 需人工关注\n\n✅ 0 项需人工关注 — 所有硬门禁通过，可直接 Finish。\n\n- Benign: `test/extra.test.mts` 补充边界单测。",
    );
    fs.writeFileSync(zhSetup.buildDesignPath, zhBuildDesign, "utf8");

    const procZh = spawnSync(process.execPath, [FINISH_SCRIPT, zhSetup.buildDesignPath], {
      encoding: "utf8",
      env: { ...process.env, CW_HEADLESS: "1" },
    });
    expect(procZh.status).toBe(0);
    expect(JSON.parse(procZh.stdout).status).toBe("completed");
  });

  it("blocks completion in --headless or CW_HEADLESS=1/true when Needs Attention is non-zero or gaps > 0 without mutating state.json", () => {
    // Case 1: non-zero Needs Attention with --headless
    const nonZero = setupVerifiedSlice("verified");
    fs.writeFileSync(
      nonZero.buildDesignPath,
      buildDesignFor(nonZero.commit).replace(
        "0 items need attention — all hard gates passed and ready to Finish.",
        "1 item needs attention:\n\n- `test/other_module.test.mts` modified assertions outside declared scope.",
      ),
      "utf8",
    );
    const stateBeforeNonZero = fs.readFileSync(nonZero.statePath, "utf8");

    const procFlag = spawnSync(
      process.execPath,
      [FINISH_SCRIPT, nonZero.buildDesignPath, "--headless"],
      { encoding: "utf8" },
    );
    expect(procFlag.status).toBe(1);
    expect(procFlag.stderr).toContain("Headless auto-finish blocked");
    expect(procFlag.stderr).toContain('Keep status "verified"');
    expect(fs.readFileSync(nonZero.statePath, "utf8")).toBe(stateBeforeNonZero);

    // Case 2: CW_HEADLESS=1 without --headless flag still blocks
    const procEnv = spawnSync(process.execPath, [FINISH_SCRIPT, nonZero.buildDesignPath], {
      encoding: "utf8",
      env: { ...process.env, CW_HEADLESS: "1" },
    });
    expect(procEnv.status).toBe(1);
    expect(procEnv.stderr).toContain("Headless auto-finish blocked");
    expect(fs.readFileSync(nonZero.statePath, "utf8")).toBe(stateBeforeNonZero);

    // Case 3: coverage.gaps > 0 with CW_HEADLESS=true
    const withGap = setupVerifiedSlice("verified");
    const gapState = JSON.parse(fs.readFileSync(withGap.statePath, "utf8"));
    gapState.slices["rate-limiter"].build.coverage = { tested: 1, gaps: 1 };
    const serializedGapState = `${JSON.stringify(gapState, null, 2)}\n`;
    fs.writeFileSync(withGap.statePath, serializedGapState, "utf8");

    const procGap = spawnSync(process.execPath, [FINISH_SCRIPT, withGap.buildDesignPath], {
      encoding: "utf8",
      env: { ...process.env, CW_HEADLESS: "true" },
    });
    expect(procGap.status).toBe(1);
    expect(procGap.stderr).toContain("coverage.gaps");
    expect(fs.readFileSync(withGap.statePath, "utf8")).toBe(serializedGapState);
  });

  it("allows interactive finish without --headless or CW_HEADLESS even when Needs Attention items exist", () => {
    const { buildDesignPath, statePath, commit } = setupVerifiedSlice("verified");
    fs.writeFileSync(
      buildDesignPath,
      buildDesignFor(commit).replace(
        "0 items need attention — all hard gates passed and ready to Finish.",
        "1 item needs attention:\n\n- Reviewer approved structural delta.",
      ),
      "utf8",
    );

    const envWithoutHeadless = { ...process.env, CW_HEADLESS: undefined };
    const proc = spawnSync(process.execPath, [FINISH_SCRIPT, buildDesignPath], {
      encoding: "utf8",
      env: envWithoutHeadless,
    });
    expect(proc.status).toBe(0);
    expect(JSON.parse(proc.stdout).status).toBe("completed");
    expect(JSON.parse(fs.readFileSync(statePath, "utf8")).slices["rate-limiter"].status).toBe(
      "completed",
    );
  });
});

describe("finishBuild & loadPostFinishHooks (unit)", () => {
  it("throws and leaves state.json untouched when finishBuild sees missing or blank test_commands", () => {
    const { buildDesignPath, statePath } = setupVerifiedSlice("verified");
    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    state.slices["rate-limiter"].build.test_commands = ["   "];
    const serialized = `${JSON.stringify(state, null, 2)}\n`;
    fs.writeFileSync(statePath, serialized, "utf8");

    expect(() => finishBuild({ buildDesignPath })).toThrow(/test_commands/);
    expect(fs.readFileSync(statePath, "utf8")).toBe(serialized);
  });

  it("records timeout non-blockingly and still executes subsequent hooks", () => {
    const { projectRoot, buildDesignPath, statePath } = setupVerifiedSlice("verified");
    const markerPath = path.join(projectRoot, ".cw", "after-timeout.txt");
    fs.writeFileSync(
      path.join(projectRoot, ".cw", "config.yaml"),
      [
        "build:",
        "  post_finish:",
        "    hooks:",
        '      - "node -e \\"setTimeout(() => {}, 5000)\\""',
        "      - \"node -e \\\"require('fs').writeFileSync('.cw/after-timeout.txt', 'done')\\\"\"",
      ].join("\n"),
      "utf8",
    );

    const result = finishBuild({
      buildDesignPath,
      hookTimeoutMs: 150,
    });

    expect(result.status).toBe("completed");
    expect(result.post_finish_hooks).toHaveLength(2);
    expect(result.post_finish_hooks[0].ok).toBe(false);
    expect(result.post_finish_hooks[0].exit_code).toBeNull();
    expect(result.post_finish_hooks[0].error).toMatch(/timeout|ETIMEDOUT/i);
    expect(result.post_finish_hooks[1]).toMatchObject({ ok: true, exit_code: 0 });
    expect(fs.readFileSync(markerPath, "utf8")).toBe("done");

    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(state.slices["rate-limiter"].status).toBe("completed");
  });

  it("matches cw-design parseCwConfigYaml output identically across complex YAML hook cases", () => {
    const yamlSamples = [
      `
build:
  post_finish:
    hooks:
      - "codegraph index" # comment
      - 'git add .cw/ && git commit -m "chore(cw): finish $CW_SLICE_ID"'
      - "echo \\"quoted: #1\\" && echo 'a\\\\b'"
      - "   "
    other_list:
      - "should-not-leak"
`,
      `
build:
  post_finish:
    hooks: ["codegraph index", 'echo "x, y # z"', ""] # inline
`,
      `
build:
  post_finish:
    hooks: []
`,
    ];

    for (const sample of yamlSamples) {
      const projectRoot = fs.mkdtempSync(path.join(os.tmpdir(), "cw-hook-parity-"));
      tempDirs.push(projectRoot);
      fs.mkdirSync(path.join(projectRoot, ".cw"), { recursive: true });
      fs.writeFileSync(path.join(projectRoot, ".cw", "config.yaml"), sample, "utf8");

      const fromBuild = loadPostFinishHooks(projectRoot);
      const fromDesign = parseCwConfigYaml(sample).build.post_finish.hooks;
      expect(fromBuild).toEqual(fromDesign);
    }
  });

  it("conservatively inspects Needs Attention sections for zero vs non-zero attention items", () => {
    const cleanEn = "## Needs Attention\n\n0 items need attention — all hard gates passed.\n";
    expect(inspectNeedsAttentionSection(cleanEn).isZero).toBe(true);

    const cleanZhWithBenignTable = [
      "## 需人工关注",
      "",
      "🟢 **0 项需人工关注** — 所有硬门禁通过。",
      "",
      "| 来源 | 判定 | 说明 |",
      "| --- | --- | --- |",
      "| `test/extra.test.mts` | 良性 (Benign) | 补充边界用例 |",
    ].join("\n");
    expect(inspectNeedsAttentionSection(cleanZhWithBenignTable).isZero).toBe(true);

    const mixedWithWarning = [
      "## 需人工关注",
      "",
      "0 项需人工关注 — 所有硬门禁通过。",
      "",
      "- ⚠️ 未声明的测试修改影响了另一个模块。",
    ].join("\n");
    expect(inspectNeedsAttentionSection(mixedWithWarning).isZero).toBe(false);

    const mixedWithNonBenignBullet = [
      "## Needs Attention",
      "",
      "0 items need attention — all hard gates passed.",
      "",
      "- `src/other.ts` has an unresolved behavioral change.",
    ].join("\n");
    expect(inspectNeedsAttentionSection(mixedWithNonBenignBullet).isZero).toBe(false);

    const mixedWithNonBenignTable = [
      "## Needs Attention",
      "",
      "0 items need attention — all hard gates passed.",
      "",
      "| Source | Verdict | Note |",
      "| --- | --- | --- |",
      "| `test/other.test.mts` | Needs Attention | Changed shared fixture |",
    ].join("\n");
    expect(inspectNeedsAttentionSection(mixedWithNonBenignTable).isZero).toBe(false);

    const ambiguousText = "## Needs Attention\n\nLooks mostly fine.\n";
    expect(inspectNeedsAttentionSection(ambiguousText).isZero).toBe(false);
  });
});

describe("cw-build standalone skill assets & zero-dependency scripts", () => {
  it("ships SKILL.md covering v0.7.1 1+1 isolation, Blast Radius gate, verifier calibration, engineering discipline, and slimmed build-design", () => {
    const skillMd = fs.readFileSync(path.resolve("skills/cw-build/SKILL.md"), "utf8");
    expect(skillMd).toContain("~/.config/cw/prefs/build.md");
    expect(skillMd).toContain("CW_PREFS_DIR");
    expect(skillMd).toContain("cw-prefs");
    expect(skillMd).toContain("CW_VERIFIER_CMD");
    expect(skillMd).toContain("check_blast_radius.mjs");
    expect(skillMd).toContain("Single-Caller Ban");
    expect(skillMd).toContain("Prune / Retire");
    expect(skillMd).toContain("Anti-Nitpick Calibration");
    expect(skillMd).toContain("Stop-on-Policy-Gap");
    expect(skillMd).toContain("Retry Circuit Breaker");
    expect(skillMd).toContain("Fresh Verification Discipline");
    expect(skillMd).toContain("Conditional PBT");
    expect(skillMd).toContain("## Structural Delta` / `## 结构偏差");
    expect(skillMd).toContain("## Verification & Coverage` / `## 验证与覆盖");
    expect(skillMd).toContain("## Delivered Files` / `## 交付文件");
    expect(skillMd).toContain("Branch Coverage");
    expect(skillMd).toContain("Automated Test Evidence");
    expect(skillMd).toContain("核心规则验证（自动化测试证据）");
    expect(skillMd).toContain("边界情况验证（自动化测试证据）");
    expect(skillMd).toContain("独立 Verifier 语义复核");
    expect(skillMd).toMatch(/Triple Verification|三重验证/);
    expect(skillMd).toContain("Machine-Verified Evidence (Not Required for Human Review)");
    expect(skillMd).toContain("start_build.mjs");
    expect(skillMd).toContain("validate_build_trace.mjs");
    expect(skillMd).toContain("verify_build_design.mjs");
    expect(skillMd).toContain("finish_build.mjs");
    expect(skillMd).toContain("trace.build.tmp.json");
    expect(skillMd).toContain("--design-trace");
    expect(skillMd).toContain("build-delta");
    expect(skillMd).toMatch(/Dual-Track Audit|双轨审计/);
    expect(skillMd).toMatch(/\[R1\]/);
    expect(skillMd).toMatch(/Acceptance Tests/i);
    expect(skillMd).toMatch(/Unit Tests/i);
    expect(skillMd).toMatch(/git diff/i);
    expect(skillMd).toContain("Avoid Duplicating `Architecture & Data`");
    expect(skillMd).not.toContain("Max 2 Rounds");
    expect(skillMd).not.toContain("Delivered Files & Execution Trace");
  });

  it("ships SKILL.md covering exception-first build pipeline and semantic triage (cw080-01)", () => {
    const skillMd = fs.readFileSync(path.resolve("skills/cw-build/SKILL.md"), "utf8");
    expect(skillMd).toContain("test_out_of_bounds");
    expect(skillMd).toContain("## Needs Attention` / `## 需人工关注");
    expect(skillMd).toContain("Benign");
    expect(skillMd).toContain("Needs Attention");
    expect(skillMd).toContain("0 items need attention");
    expect(skillMd).toContain("0 项需人工关注");
  });

  it("ships SKILL.md covering headless outer-loop build protocol (cw080-04)", () => {
    const skillMd = fs.readFileSync(path.resolve("skills/cw-build/SKILL.md"), "utf8");
    expect(skillMd).toContain("Headless Mode Protocol");
    expect(skillMd).toContain("--headless");
    expect(skillMd).toContain("CW_HEADLESS");
  });

  it("has zero external runtime imports in compiled .mjs scripts", () => {
    const scriptsDir = path.resolve("skills/cw-build/scripts");
    for (const name of [
      "state.mjs",
      "start_build.mjs",
      "check_blast_radius.mjs",
      "validate_build_trace.mjs",
      "verify_build_design.mjs",
      "finish_build.mjs",
    ]) {
      const source = fs.readFileSync(path.join(scriptsDir, name), "utf8");
      const imports = [...source.matchAll(/from\s+["']([^"']+)["']/g)].map((m) => m[1]);
      for (const spec of imports) {
        expect(spec.startsWith("node:") || spec.startsWith("./")).toBe(true);
      }
      expect(() =>
        execFileSync(process.execPath, ["--check", path.join(scriptsDir, name)]),
      ).not.toThrow();
    }
  });
});
