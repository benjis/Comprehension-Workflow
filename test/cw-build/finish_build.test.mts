import { execFileSync, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";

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
    expect(skillMd).toContain("test_out_of_bounds");
    expect(skillMd).toContain("## Needs Attention` / `## 需人工关注");
    expect(skillMd).toContain("Benign");
    expect(skillMd).toContain("Needs Attention");
    expect(skillMd).toContain("0 items need attention");
    expect(skillMd).toContain("0 项需人工关注");
    expect(skillMd).not.toContain("Max 2 Rounds");
    expect(skillMd).not.toContain("Delivered Files & Execution Trace");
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
