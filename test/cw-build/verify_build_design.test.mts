import { execFileSync, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { assertCleanWorkspaceOutsideCw } from "../../src/cw-build/state.mts";
import {
  validateBuildDesignMarkdown,
  verifyBuildDesign,
} from "../../src/cw-build/verify_build_design.mts";

const VERIFY_SCRIPT = path.resolve("skills/cw-build/scripts/verify_build_design.mjs");

const APPROVED_EN_DESIGN = `# Token Bucket Rate Limiter

## Goal & Scope

Enforce per-API-key request quotas at the HTTP gateway.

## Usage

\`\`\`text
$ rate-limit check --key api_123
ALLOWED remaining=99
\`\`\`

## Business Rules

> Caution: Core business laws and edge cases below—if anything looks wrong, push back here before continuing.

### Core Rules

- Never allow requests past quota.

### Product Edge Cases

None — all externally observable edge cases are already locked by the spec.

## Assumptions & Trade-offs

> Caution: Review these defaults and irreversible choices first—if you disagree, stop and push back before reading Architecture.

### Assumptions

None — all prerequisites are explicitly locked by the spec.

### Irreversible Trade-offs

None — all decisions in this slice are reversible and fully specified.

## Architecture & Data

\`\`\`ts
export function checkQuota(apiKey: string, nowMs: number): QuotaResult;
\`\`\`

### Blast Radius

- **Touch / Modify**
  - \`src/rate_limiter.mts\` — new module.
`;

function makeBuildDesign(commit: string, revision = 1, useChinese = false): string {
  const headings = useChinese
    ? {
        attention: "## 需人工关注",
        delta: "## 结构偏差",
        verification: "## 验证与覆盖",
        delivered: "## 交付文件",
        goal: "## 目标与范围",
        usage: "## 用法",
        rules: "## 核心业务逻辑",
        assumptions: "## 前提与关键取舍",
        arch: "## 架构与数据",
      }
    : {
        attention: "## Needs Attention",
        delta: "## Structural Delta",
        verification: "## Verification & Coverage",
        delivered: "## Delivered Files",
        goal: "## Goal & Scope",
        usage: "## Usage",
        rules: "## Business Rules",
        assumptions: "## Assumptions & Trade-offs",
        arch: "## Architecture & Data",
      };

  const attentionBody = useChinese
    ? "0 项需人工关注 — 所有硬门禁通过，可直接 Finish。"
    : "0 items need attention — all hard gates passed and ready to Finish.";

  return `# Token Bucket Rate Limiter — Build Design

- **Approved Design**: \`revision ${revision}\`
- **Source Commit**: \`${commit}\`

${headings.attention}

${attentionBody}

${headings.delta}

None — implementation matches Approved Design (revision ${revision}) with no structural delta.

${headings.verification}

Coverage: N/A (no coverage tool configured)

### ${useChinese ? "核心规则" : "Core Rules"}

- ✅ **Never allow requests past quota**
  - \`rate_limiter.test.mts\`
    - \`rejects requests past quota\`

<details>
<summary>Machine-Verified Evidence (Not Required for Human Review)</summary>

- Command: \`npm run test:ts\` (12 passed, 0 failed)
- Tests: \`test/rate_limiter.test.mts\`

</details>

${headings.delivered}

- 🟢 **Added**: \`src/rate_limiter.mts\`

${headings.goal}

<details>
<summary>Unchanged from Approved Design</summary>

Enforce per-API-key request quotas at the HTTP gateway.

</details>

${headings.usage}

<details>
<summary>Unchanged from Approved Design</summary>

\`\`\`text
$ rate-limit check --key api_123
ALLOWED remaining=99
\`\`\`

</details>

${headings.rules}

<details>
<summary>Unchanged from Approved Design</summary>

- Never allow requests past quota.

</details>

${headings.assumptions}

<details>
<summary>Unchanged from Approved Design</summary>

None — all decisions in this slice are reversible and fully specified.

</details>

${headings.arch}

\`\`\`ts
export function checkQuota(apiKey: string, nowMs: number): QuotaResult;
\`\`\`
`;
}

const tempDirs: string[] = [];

function sha256(content: string | Buffer): string {
  return crypto.createHash("sha256").update(content).digest("hex");
}

function setupRepoWithCommit() {
  const projectRoot = fs.mkdtempSync(path.join(os.tmpdir(), "cw-build-verify-"));
  tempDirs.push(projectRoot);
  execFileSync("git", ["init", "-b", "feat/rate-limiter"], { cwd: projectRoot, stdio: "ignore" });
  execFileSync("git", ["config", "user.email", "test@example.com"], {
    cwd: projectRoot,
    stdio: "ignore",
  });
  execFileSync("git", ["config", "user.name", "Test User"], { cwd: projectRoot, stdio: "ignore" });
  fs.writeFileSync(path.join(projectRoot, "README.md"), "# test\n", "utf8");
  execFileSync("git", ["add", "README.md"], { cwd: projectRoot, stdio: "ignore" });
  execFileSync("git", ["commit", "-m", "base"], { cwd: projectRoot, stdio: "ignore" });
  const baseCommit = execFileSync("git", ["rev-parse", "HEAD"], {
    cwd: projectRoot,
    encoding: "utf8",
  }).trim();

  fs.mkdirSync(path.join(projectRoot, "src"), { recursive: true });
  fs.writeFileSync(path.join(projectRoot, "src", "rate_limiter.mts"), "export const ok = true;\n");
  execFileSync("git", ["add", "src/rate_limiter.mts"], { cwd: projectRoot, stdio: "ignore" });
  execFileSync("git", ["commit", "-m", "implement rate limiter"], {
    cwd: projectRoot,
    stdio: "ignore",
  });
  const headCommit = execFileSync("git", ["rev-parse", "HEAD"], {
    cwd: projectRoot,
    encoding: "utf8",
  }).trim();

  const sliceDir = path.join(projectRoot, ".cw", "slices", "rate-limiter");
  fs.mkdirSync(sliceDir, { recursive: true });
  const designPath = path.join(sliceDir, "design.md");
  fs.writeFileSync(designPath, APPROVED_EN_DESIGN, "utf8");
  const buildDesignPath = path.join(sliceDir, "build-design.md");
  fs.writeFileSync(buildDesignPath, makeBuildDesign(headCommit, 1), "utf8");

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
            status: "implementing",
            design: {
              path: ".cw/slices/rate-limiter/design.md",
              sha256: sha256(APPROVED_EN_DESIGN),
              revision: 1,
              approved_at: "2026-12-21T08:25:00.000Z",
              human_response: "Approved",
            },
            build: {
              base_commit: baseCommit,
            },
          },
        },
      },
      null,
      2,
    )}\n`,
    "utf8",
  );

  return { projectRoot, designPath, buildDesignPath, statePath, baseCommit, headCommit };
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("validateBuildDesignMarkdown (unit)", () => {
  const sampleSha = "c4f912a3e8b7451290ab34cd56ef789012345678";

  it("accepts a valid English build-design.md in v0.7.1 order with Delivered Files", () => {
    const result = validateBuildDesignMarkdown(makeBuildDesign(sampleSha, 1), {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(result.ok).toBe(true);
    expect(result.issues).toEqual([]);
  });

  it("accepts fully Chinese build-design.md headings (结构偏差, 验证与覆盖, 交付文件, and 5 Chinese sections)", () => {
    const result = validateBuildDesignMarkdown(makeBuildDesign(sampleSha, 1, true), {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(result.ok).toBe(true);
    expect(result.issues).toEqual([]);
  });

  it("rejects legacy v0.7.0 section order (Architecture & Data at position 3) and legacy headings", () => {
    const legacyOrder = makeBuildDesign(sampleSha, 1)
      .replace("## Business Rules", "## TempRules")
      .replace("## Architecture & Data", "## Business Rules")
      .replace("## TempRules", "## Architecture & Data");
    const orderResult = validateBuildDesignMarkdown(legacyOrder, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(orderResult.ok).toBe(false);
    expect(orderResult.issues.some((i) => /order/i.test(i.message))).toBe(true);

    const legacyEnHeading = makeBuildDesign(sampleSha, 1).replace(
      "## Business Rules",
      "## Rules & Edge Cases",
    );
    const enResult = validateBuildDesignMarkdown(legacyEnHeading, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(enResult.ok).toBe(false);
    expect(enResult.issues.some((i) => /Business Rules/i.test(i.message))).toBe(true);

    const legacyZhHeading = makeBuildDesign(sampleSha, 1, true)
      .replace("## 核心业务逻辑", "## 规则与边界情况")
      .replace("## 前提与关键取舍", "## 假设与权衡");
    const zhResult = validateBuildDesignMarkdown(legacyZhHeading, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(zhResult.ok).toBe(false);
    expect(zhResult.issues.some((i) => /核心业务逻辑/.test(i.message))).toBe(true);
    expect(zhResult.issues.some((i) => /前提与关键取舍/.test(i.message))).toBe(true);
  });

  it("rejects missing, empty, or misplaced Delivered Files section", () => {
    const missingDelivered = makeBuildDesign(sampleSha, 1).replace(
      /## Delivered Files[\s\S]*?(?=## Goal & Scope)/,
      "",
    );
    const resMissing = validateBuildDesignMarkdown(missingDelivered, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(resMissing.ok).toBe(false);
    expect(resMissing.issues.some((i) => /Delivered Files/.test(i.message))).toBe(true);

    const misplacedDelivered = makeBuildDesign(sampleSha, 1)
      .replace(/## Delivered Files[\s\S]*?(?=## Goal & Scope)/, "")
      .concat("\n## Delivered Files\n\n- 🟢 **Added**: `src/rate_limiter.mts`\n");
    const resMisplaced = validateBuildDesignMarkdown(misplacedDelivered, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(resMisplaced.ok).toBe(false);
    expect(resMisplaced.issues.some((i) => /Delivered Files/.test(i.message))).toBe(true);
  });

  it("rejects leftover construction-phase Agent Guardrails blocks in build-design.md", () => {
    const withGuardrails = makeBuildDesign(sampleSha, 1).concat(
      "\n<details>\n<summary>Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist (Not Required for Human Review)</summary>\n\n- [ ] leftover check\n\n</details>\n",
    );
    const result = validateBuildDesignMarkdown(withGuardrails, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(result.ok).toBe(false);
    expect(result.issues.some((i) => /Agent Guardrails/i.test(i.message))).toBe(true);
  });

  it("rejects mismatched Source Commit, missing Machine-Verified Evidence block, and missing preserved section", () => {
    const broken = makeBuildDesign("deadbeefdeadbeefdeadbeefdeadbeefdeadbeef", 1)
      .replace(/<details>\s*<summary>Machine-Verified Evidence[\s\S]*?<\/details>/, "")
      .replace("## Business Rules", "## Dropped");

    const result = validateBuildDesignMarkdown(broken, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(result.ok).toBe(false);
    expect(result.issues.some((i) => /Source Commit/i.test(i.message))).toBe(true);
    expect(result.issues.some((i) => /Machine-Verified Evidence/i.test(i.message))).toBe(true);
    expect(result.issues.some((i) => /Business Rules/i.test(i.message))).toBe(true);
  });

  it("rejects leftover {{...}} placeholders, unbalanced <details>, and verification section missing ✅/⚠️ bullet items", () => {
    const bad = makeBuildDesign(sampleSha, 1)
      .replace(
        "- ✅ **Never allow requests past quota**",
        "- OK **Never allow requests past quota**",
      )
      .replace("None — implementation", "{{todo}} None — implementation")
      .replace("</details>", "");

    const result = validateBuildDesignMarkdown(bad, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(result.ok).toBe(false);
    expect(result.issues.some((i) => /✅|⚠️/.test(i.message))).toBe(true);
    expect(result.issues.some((i) => i.message.includes("{{"))).toBe(true);
    expect(result.issues.some((i) => /<details>/i.test(i.message))).toBe(true);
  });

  it("ignores ## headings, {{...}}, and <details> tags inside fenced code blocks and inline code", () => {
    const withCode = makeBuildDesign(sampleSha, 1).replace(
      "ALLOWED remaining=99",
      "ALLOWED remaining=99\n## Not Real\n{{example}}\n<details>\n<summary>Agent Guardrails: fake</summary>",
    );
    const result = validateBuildDesignMarkdown(withCode, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(result.ok).toBe(true);
  });

  it("rejects missing, empty, or misplaced Needs Attention / 需人工关注 top section", () => {
    const missingAttention = makeBuildDesign(sampleSha, 1).replace(
      /## Needs Attention[\s\S]*?(?=## Structural Delta)/,
      "",
    );
    const resMissing = validateBuildDesignMarkdown(missingAttention, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(resMissing.ok).toBe(false);
    expect(resMissing.issues.some((i) => /Needs Attention/.test(i.message))).toBe(true);

    const emptyAttention = makeBuildDesign(sampleSha, 1, true).replace(
      "0 项需人工关注 — 所有硬门禁通过，可直接 Finish。",
      "   ",
    );
    const resEmpty = validateBuildDesignMarkdown(emptyAttention, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(resEmpty.ok).toBe(false);
    expect(resEmpty.issues.some((i) => /Needs Attention|需人工关注/.test(i.message))).toBe(true);

    const misplacedAttention = makeBuildDesign(sampleSha, 1)
      .replace(/## Needs Attention[\s\S]*?(?=## Structural Delta)/, "")
      .replace(
        "## Verification & Coverage",
        "## Needs Attention\n\n0 items need attention.\n\n## Verification & Coverage",
      );
    const resMisplaced = validateBuildDesignMarkdown(misplacedAttention, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(resMisplaced.ok).toBe(false);
    expect(resMisplaced.issues.some((i) => /Needs Attention/.test(i.message) && i.line > 1)).toBe(
      true,
    );
  });

  it("rejects collapsing the verification matrix with <details> before Machine-Verified Evidence", () => {
    const collapsedMatrix = makeBuildDesign(sampleSha, 1)
      .replace(
        "### Core Rules",
        "<details>\n<summary>Verification Matrix</summary>\n\n### Core Rules",
      )
      .replace(
        "<details>\n<summary>Machine-Verified Evidence",
        "</details>\n\n<details>\n<summary>Machine-Verified Evidence",
      );
    const result = validateBuildDesignMarkdown(collapsedMatrix, {
      expectedRevision: 1,
      expectedCommit: sampleSha,
    });
    expect(result.ok).toBe(false);
    expect(result.issues.some((i) => /<details>|collapse|折叠/i.test(i.message))).toBe(true);
  });

  it("rejects empty or whitespace-only testCommands and trims valid commands in verifyBuildDesign", () => {
    const { buildDesignPath } = setupRepoWithCommit();
    expect(() =>
      verifyBuildDesign({ buildDesignPath, testCommands: [], tested: 1, gaps: 0 }),
    ).toThrow(/non-empty/);
    expect(() =>
      verifyBuildDesign({ buildDesignPath, testCommands: ["  "], tested: 1, gaps: 0 }),
    ).toThrow(/non-empty/);

    const slice = verifyBuildDesign({
      buildDesignPath,
      testCommands: ["  npm run check  "],
      tested: 1,
      gaps: 0,
      skipTestExec: true,
    });
    expect(slice.build?.test_commands).toEqual(["npm run check"]);
  });
});

describe("verify_build_design.mjs (CLI acceptance)", () => {
  it("ignores untracked .cw/ files, derives changed_files from base_commit..HEAD, and writes verified state", () => {
    const { buildDesignPath, statePath, baseCommit, headCommit } = setupRepoWithCommit();

    const proc = spawnSync(
      process.execPath,
      [
        VERIFY_SCRIPT,
        buildDesignPath,
        "--test",
        "npm run test:ts",
        "--tested",
        "12",
        "--gaps",
        "0",
        "--skip-test-exec",
      ],
      { encoding: "utf8" },
    );
    expect(proc.status).toBe(0);

    const output = JSON.parse(proc.stdout);
    expect(output.status).toBe("verified");
    expect(output.build.base_commit).toBe(baseCommit);
    expect(output.build.source_commit).toBe(headCommit);
    expect(output.build.branch).toBe("feat/rate-limiter");
    expect(output.build.changed_files).toEqual(["src/rate_limiter.mts"]);
    expect(output.build.build_design_path).toBe(".cw/slices/rate-limiter/build-design.md");
    expect(output.build.test_commands).toEqual(["npm run test:ts"]);
    expect(output.build.coverage).toEqual({ tested: 12, gaps: 0 });
    expect(typeof output.build.verified_at).toBe("string");

    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(state.slices["rate-limiter"].status).toBe("verified");
  });

  it("fails when tracked business files are dirty outside .cw/ or when design.md is tampered", () => {
    const { projectRoot, designPath, buildDesignPath } = setupRepoWithCommit();
    fs.writeFileSync(path.join(projectRoot, "README.md"), "# dirty\n", "utf8");

    const dirty = spawnSync(
      process.execPath,
      [VERIFY_SCRIPT, buildDesignPath, "--test", "npm run test:ts", "--tested", "1", "--gaps", "0"],
      { encoding: "utf8" },
    );
    expect(dirty.status).toBe(1);
    expect(dirty.stderr).toMatch(/uncommitted|dirty/i);

    execFileSync("git", ["checkout", "--", "README.md"], { cwd: projectRoot, stdio: "ignore" });
    fs.writeFileSync(designPath, `${APPROVED_EN_DESIGN}\n<!-- drift -->\n`, "utf8");
    const tampered = spawnSync(
      process.execPath,
      [VERIFY_SCRIPT, buildDesignPath, "--test", "npm run test:ts", "--tested", "1", "--gaps", "0"],
      { encoding: "utf8" },
    );
    expect(tampered.status).toBe(1);
    expect(tampered.stderr).toMatch(/SHA-256|drift/i);
  });

  it("ignores unstaged modifications to tracked .cw/state.json (leading space in porcelain output)", () => {
    const { projectRoot, statePath } = setupRepoWithCommit();

    execFileSync("git", ["add", ".cw/state.json"], { cwd: projectRoot, stdio: "ignore" });
    execFileSync("git", ["commit", "-m", "track state"], { cwd: projectRoot, stdio: "ignore" });
    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    state.slices["rate-limiter"].note = "unstaged edit";
    fs.writeFileSync(statePath, `${JSON.stringify(state, null, 2)}\n`, "utf8");

    const porcelain = execFileSync("git", ["status", "--porcelain", "--untracked-files=all"], {
      cwd: projectRoot,
      encoding: "utf8",
    });
    expect(porcelain.startsWith(" M .cw/state.json")).toBe(true);
    expect(() => assertCleanWorkspaceOutsideCw(projectRoot)).not.toThrow();
  });

  it("rejects missing, empty, or whitespace-only --test values and trims valid commands", () => {
    const { buildDesignPath, statePath } = setupRepoWithCommit();
    expect(
      spawnSync(process.execPath, [VERIFY_SCRIPT, buildDesignPath, "--tested", "1", "--gaps", "0"])
        .status,
    ).toBe(1);

    const emptyTest = spawnSync(
      process.execPath,
      [VERIFY_SCRIPT, buildDesignPath, "--test", "", "--tested", "1", "--gaps", "0"],
      { encoding: "utf8" },
    );
    expect(emptyTest.status).toBe(1);
    expect(emptyTest.stderr).toMatch(/non-empty|--test/i);

    const blankTest = spawnSync(
      process.execPath,
      [VERIFY_SCRIPT, buildDesignPath, "--test", "   ", "--tested", "1", "--gaps", "0"],
      { encoding: "utf8" },
    );
    expect(blankTest.status).toBe(1);
    expect(blankTest.stderr).toMatch(/non-empty|--test/i);

    const mixedBlankTest = spawnSync(
      process.execPath,
      [
        VERIFY_SCRIPT,
        buildDesignPath,
        "--test",
        "npm test",
        "--test",
        "   ",
        "--tested",
        "1",
        "--gaps",
        "0",
      ],
      { encoding: "utf8" },
    );
    expect(mixedBlankTest.status).toBe(1);

    expect(
      spawnSync(process.execPath, [
        VERIFY_SCRIPT,
        buildDesignPath,
        "--test",
        "npm test",
        "--tested",
        "-1",
        "--gaps",
        "0",
      ]).status,
    ).toBe(1);

    const trimmedProc = spawnSync(
      process.execPath,
      [
        VERIFY_SCRIPT,
        buildDesignPath,
        "--test",
        "  npm run test:ts  ",
        "--tested",
        "1",
        "--gaps",
        "0",
        "--skip-test-exec",
      ],
      { encoding: "utf8" },
    );
    expect(trimmedProc.status).toBe(0);
    const savedState = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(savedState.slices["rate-limiter"].build.test_commands).toEqual(["npm run test:ts"]);
  });

  it("executes --test commands by default and fails without mutating state when a command exits non-zero", () => {
    const { buildDesignPath, statePath } = setupRepoWithCommit();

    const failProc = spawnSync(
      process.execPath,
      [
        VERIFY_SCRIPT,
        buildDesignPath,
        "--test",
        `${JSON.stringify(process.execPath)} -e "process.exit(1)"`,
        "--tested",
        "1",
        "--gaps",
        "0",
      ],
      { encoding: "utf8" },
    );
    expect(failProc.status).toBe(1);
    expect(failProc.stderr).toMatch(/Test command failed/i);
    const stateAfterFail = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(stateAfterFail.slices["rate-limiter"].status).toBe("implementing");

    const passProc = spawnSync(
      process.execPath,
      [
        VERIFY_SCRIPT,
        buildDesignPath,
        "--test",
        `${JSON.stringify(process.execPath)} -e "process.exit(0)"`,
        "--tested",
        "1",
        "--gaps",
        "0",
      ],
      { encoding: "utf8" },
    );
    expect(passProc.status).toBe(0);
    const stateAfterPass = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(stateAfterPass.slices["rate-limiter"].status).toBe("verified");
  });

  it("rejects under-reported --gaps when build-design.md contains visible ⚠️ gap items", () => {
    const { buildDesignPath, headCommit } = setupRepoWithCommit();
    const gappedDoc = makeBuildDesign(headCommit, 1).replace(
      "- ✅ **Never allow requests past quota**",
      "- ⚠️ **Gap: burst refill boundary untested**",
    );
    fs.writeFileSync(buildDesignPath, gappedDoc, "utf8");

    const liedProc = spawnSync(
      process.execPath,
      [
        VERIFY_SCRIPT,
        buildDesignPath,
        "--test",
        `${JSON.stringify(process.execPath)} -e "process.exit(0)"`,
        "--tested",
        "0",
        "--gaps",
        "0",
      ],
      { encoding: "utf8" },
    );
    expect(liedProc.status).toBe(1);
    expect(liedProc.stderr).toMatch(/contradicts.*⚠️/i);

    const honestProc = spawnSync(
      process.execPath,
      [
        VERIFY_SCRIPT,
        buildDesignPath,
        "--test",
        `${JSON.stringify(process.execPath)} -e "process.exit(0)"`,
        "--tested",
        "0",
        "--gaps",
        "1",
      ],
      { encoding: "utf8" },
    );
    expect(honestProc.status).toBe(0);
  });
});
