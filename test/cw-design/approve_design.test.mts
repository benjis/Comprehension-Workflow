import { spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";

const APPROVE_SCRIPT = path.resolve("skills/cw-design/scripts/approve_design.mjs");

const VALID_DRAFT = `# Token Bucket Rate Limiter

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

- A depleted bucket must never allow a request before refill.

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
// Checks whether a request is permitted under the key's quota.
//   Input: apiKey = "api_123", nowMs = 1700000000000
//   Output: { allowed: true, remaining: 99 }
export function checkQuota(apiKey: string, nowMs: number): QuotaResult;
\`\`\`

### Blast Radius

- **Touch / Modify**
  - \`src/gateway/middleware.ts\` — invokes \`checkQuota\` before routing.
`;

const tempDirs: string[] = [];

function makeValidTrace(sliceId: string) {
  return {
    schemaVersion: 1,
    slice: sliceId,
    nodes: [
      { id: "R1", type: "requirement", kind: "business", summary: "Enforce per-key request quota" },
      {
        id: "D1",
        type: "design",
        kind: "rule",
        origin: "design",
        summary: "Reject requests when bucket is depleted",
      },
    ],
    edges: [{ from: "R1", to: "D1", relation: "realized_by" }],
  };
}

function createProjectWithDraft(
  sliceId: string,
  content = VALID_DRAFT,
  options: { withTrace?: boolean; trace?: unknown } = {},
) {
  const projectRoot = fs.mkdtempSync(path.join(os.tmpdir(), "cw-design-approve-"));
  tempDirs.push(projectRoot);
  const draftDir = path.join(projectRoot, ".cw", "slices", sliceId);
  fs.mkdirSync(draftDir, { recursive: true });
  const draftPath = path.join(draftDir, "design.md");
  fs.writeFileSync(draftPath, content, "utf8");
  if (options.withTrace !== false) {
    const traceData = options.trace ?? makeValidTrace(sliceId);
    fs.writeFileSync(
      path.join(draftDir, "trace.json"),
      `${JSON.stringify(traceData, null, 2)}\n`,
      "utf8",
    );
  }
  return { projectRoot, draftPath, tracePath: path.join(draftDir, "trace.json") };
}

function sha256(filePath: string): string {
  return crypto.createHash("sha256").update(fs.readFileSync(filePath)).digest("hex");
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("approve_design.mjs (CLI acceptance)", () => {
  it("derives project and slice_id from draft path, hashes on-disk bytes, and writes .cw/state.json", () => {
    const { projectRoot, draftPath } = createProjectWithDraft("rate-limiter");
    const expectedHash = sha256(draftPath);

    const proc = spawnSync(process.execPath, [APPROVE_SCRIPT, draftPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);

    const output = JSON.parse(proc.stdout);
    expect(output.slice_id).toBe("rate-limiter");
    expect(output.title).toBe("Token Bucket Rate Limiter");
    expect(output.status).toBe("design_approved");
    expect(output.design.path).toBe(".cw/slices/rate-limiter/design.md");
    expect(output.design.sha256).toBe(expectedHash);
    expect(output.design.revision).toBe(1);
    expect(output.design.human_response).toBe("Approved");

    const state = JSON.parse(fs.readFileSync(path.join(projectRoot, ".cw", "state.json"), "utf8"));
    expect(state.schema_version).toBe(1);
    expect(state.active_slice).toBe("rate-limiter");
    expect(state.slices["rate-limiter"]).toEqual(output);
  });

  it("captures manual human edits on disk before approval", () => {
    const { draftPath } = createProjectWithDraft("rate-limiter");
    const edited = VALID_DRAFT.replace("Token Bucket Rate Limiter", "Custom Quota Limiter");
    fs.writeFileSync(draftPath, edited, "utf8");

    const proc = spawnSync(
      process.execPath,
      [APPROVE_SCRIPT, draftPath, "--response", "LGTM after manual edit"],
      { encoding: "utf8" },
    );
    expect(proc.status).toBe(0);
    const output = JSON.parse(proc.stdout);
    expect(output.title).toBe("Custom Quota Limiter");
    expect(output.design.sha256).toBe(sha256(draftPath));
    expect(output.design.human_response).toBe("LGTM after manual edit");
  });

  it("refuses to write .cw/state.json when draft fails validation", () => {
    const invalidDraft = VALID_DRAFT.replace(
      "Enforce per-API-key request quotas at the HTTP gateway.",
      "{{unfilled_scope}}",
    );
    const { projectRoot, draftPath } = createProjectWithDraft("rate-limiter", invalidDraft);

    const proc = spawnSync(process.execPath, [APPROVE_SCRIPT, draftPath], { encoding: "utf8" });
    expect(proc.status).toBe(1);
    expect(proc.stderr).toContain("[cw-design:approve] FAILED:");
    expect(fs.existsSync(path.join(projectRoot, ".cw", "state.json"))).toBe(false);
  });

  it("rejects non-canonical paths, invalid slice IDs, and symlink escapes", () => {
    const { projectRoot } = createProjectWithDraft("rate-limiter");
    const randomFile = path.join(projectRoot, "design.md");
    fs.writeFileSync(randomFile, VALID_DRAFT, "utf8");

    const badPath = spawnSync(process.execPath, [APPROVE_SCRIPT, randomFile], { encoding: "utf8" });
    expect(badPath.status).toBe(1);
    expect(badPath.stderr).toMatch(/\.cw\/slices\/<slice-id>\/design\.md/);

    const badId = createProjectWithDraft("Invalid_Slice");
    const resBadId = spawnSync(process.execPath, [APPROVE_SCRIPT, badId.draftPath], {
      encoding: "utf8",
    });
    expect(resBadId.status).toBe(1);

    const outsideDir = fs.mkdtempSync(path.join(os.tmpdir(), "cw-design-outside-"));
    tempDirs.push(outsideDir);
    const outsideFile = path.join(outsideDir, "design.md");
    fs.writeFileSync(outsideFile, VALID_DRAFT, "utf8");
    const symSliceDir = path.join(projectRoot, ".cw", "slices", "sym-slice");
    fs.mkdirSync(symSliceDir, { recursive: true });
    const symDraft = path.join(symSliceDir, "design.md");
    fs.symlinkSync(outsideFile, symDraft);

    const resSym = spawnSync(process.execPath, [APPROVE_SCRIPT, symDraft], { encoding: "utf8" });
    expect(resSym.status).toBe(1);
  });

  it("is idempotent without --supersede when bytes are unchanged, and refuses overwrite when changed", () => {
    const { projectRoot, draftPath } = createProjectWithDraft("rate-limiter");
    const first = spawnSync(process.execPath, [APPROVE_SCRIPT, draftPath], { encoding: "utf8" });
    expect(first.status).toBe(0);
    const firstRecord = JSON.parse(first.stdout);

    const second = spawnSync(process.execPath, [APPROVE_SCRIPT, draftPath], { encoding: "utf8" });
    expect(second.status).toBe(0);
    expect(JSON.parse(second.stdout)).toEqual(firstRecord);

    fs.writeFileSync(draftPath, `${VALID_DRAFT}\n<!-- edited -->\n`, "utf8");
    const overwrite = spawnSync(process.execPath, [APPROVE_SCRIPT, draftPath], {
      encoding: "utf8",
    });
    expect(overwrite.status).toBe(1);
    expect(overwrite.stderr).toContain("--supersede");

    const state = JSON.parse(fs.readFileSync(path.join(projectRoot, ".cw", "state.json"), "utf8"));
    expect(state.slices["rate-limiter"].design.revision).toBe(1);
    expect(state.slices["rate-limiter"].design.sha256).toBe(firstRecord.design.sha256);
  });

  it("handles --supersede: bumps revision preserving cw-build fields on change, exits 1 when unchanged", () => {
    const { projectRoot, draftPath } = createProjectWithDraft("rate-limiter");
    spawnSync(process.execPath, [APPROVE_SCRIPT, draftPath], { encoding: "utf8" });

    const noop = spawnSync(process.execPath, [APPROVE_SCRIPT, draftPath, "--supersede"], {
      encoding: "utf8",
    });
    expect(noop.status).toBe(1);
    expect(noop.stderr).toMatch(/unchanged/i);

    const statePath = path.join(projectRoot, ".cw", "state.json");
    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    state.slices["rate-limiter"].status = "implementing";
    state.slices["rate-limiter"].branch = "feat/implementation/rate-limiter";
    state.slices["rate-limiter"].verification = { result: "design_defect" };
    fs.writeFileSync(statePath, JSON.stringify(state, null, 2), "utf8");

    fs.writeFileSync(draftPath, VALID_DRAFT.replace("HTTP gateway", "API gateway"), "utf8");
    const superseded = spawnSync(process.execPath, [APPROVE_SCRIPT, draftPath, "--supersede"], {
      encoding: "utf8",
    });
    expect(superseded.status).toBe(0);

    const updated = JSON.parse(superseded.stdout);
    expect(updated.status).toBe("design_approved");
    expect(updated.design.revision).toBe(2);
    expect(updated.design.sha256).toBe(sha256(draftPath));
    expect(updated.branch).toBe("feat/implementation/rate-limiter");
    expect(updated.verification).toEqual({ result: "design_defect" });
  });

  it("preserves other slices in .cw/state.json and fails fast on malformed or wrong-schema state.json", () => {
    const { projectRoot, draftPath: firstDraft } = createProjectWithDraft("slice-one");
    expect(spawnSync(process.execPath, [APPROVE_SCRIPT, firstDraft]).status).toBe(0);

    const secondDir = path.join(projectRoot, ".cw", "slices", "slice-two");
    fs.mkdirSync(secondDir, { recursive: true });
    const secondDraft = path.join(secondDir, "design.md");
    fs.writeFileSync(secondDraft, VALID_DRAFT.replace("Token Bucket Rate Limiter", "Slice Two"));
    fs.writeFileSync(
      path.join(secondDir, "trace.json"),
      `${JSON.stringify(makeValidTrace("slice-two"), null, 2)}\n`,
      "utf8",
    );

    expect(spawnSync(process.execPath, [APPROVE_SCRIPT, secondDraft]).status).toBe(0);
    const statePath = path.join(projectRoot, ".cw", "state.json");
    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(state.active_slice).toBe("slice-two");
    expect(Object.keys(state.slices).sort()).toEqual(["slice-one", "slice-two"]);

    fs.writeFileSync(statePath, "{ broken json", "utf8");
    const broken = spawnSync(process.execPath, [APPROVE_SCRIPT, secondDraft], { encoding: "utf8" });
    expect(broken.status).toBe(1);
    expect(fs.readFileSync(statePath, "utf8")).toBe("{ broken json");

    fs.writeFileSync(statePath, JSON.stringify({ schema_version: 99, slices: {} }), "utf8");
    const wrongVer = spawnSync(process.execPath, [APPROVE_SCRIPT, secondDraft], {
      encoding: "utf8",
    });
    expect(wrongVer.status).toBe(1);
  });

  it("refuses approval when trace.json is missing, invalid, or mismatched with slice_id", () => {
    const missing = createProjectWithDraft("rate-limiter", VALID_DRAFT, { withTrace: false });
    const resMissing = spawnSync(process.execPath, [APPROVE_SCRIPT, missing.draftPath], {
      encoding: "utf8",
    });
    expect(resMissing.status).toBe(1);
    expect(resMissing.stderr).toContain("Missing trace graph");
    expect(fs.existsSync(path.join(missing.projectRoot, ".cw", "state.json"))).toBe(false);

    const invalid = createProjectWithDraft("rate-limiter", VALID_DRAFT, {
      trace: {
        schemaVersion: 1,
        slice: "rate-limiter",
        nodes: [{ id: "R1", type: "requirement", kind: "business", summary: "Orphan req" }],
        edges: [],
      },
    });
    const resInvalid = spawnSync(process.execPath, [APPROVE_SCRIPT, invalid.draftPath], {
      encoding: "utf8",
    });
    expect(resInvalid.status).toBe(1);
    expect(resInvalid.stderr).toContain("Trace validation failed");
    expect(fs.existsSync(path.join(invalid.projectRoot, ".cw", "state.json"))).toBe(false);

    const mismatched = createProjectWithDraft("rate-limiter", VALID_DRAFT, {
      trace: makeValidTrace("other-slice"),
    });
    const resMismatch = spawnSync(process.execPath, [APPROVE_SCRIPT, mismatched.draftPath], {
      encoding: "utf8",
    });
    expect(resMismatch.status).toBe(1);
    expect(resMismatch.stderr).toContain('expected "rate-limiter"');
    expect(fs.existsSync(path.join(mismatched.projectRoot, ".cw", "state.json"))).toBe(false);
  });
});

describe("cw-design standalone skill assets & package contract", () => {
  it("ships SKILL.md and assets/design-draft.md with v0.7.1 bilingual headings, standards, and prefs path", () => {
    const skillMd = fs.readFileSync(path.resolve("skills/cw-design/SKILL.md"), "utf8");
    expect(skillMd).toContain("~/.config/cw/prefs/design.md");
    expect(skillMd).toContain("CW_PREFS_DIR");
    expect(skillMd).toContain("cw-prefs");
    expect(skillMd).toContain("Readiness Gate");
    expect(skillMd).toContain("Match Format to Information Shape");
    expect(skillMd).toContain("Primary Deliverable Visibility");
    expect(skillMd).toContain("Adequacy & Active Pruning");
    expect(skillMd).toContain("Single-Caller Ban");
    expect(skillMd).toContain("No Speculative Knobs");
    expect(skillMd).toContain("No Backward Compatibility by Default");
    expect(skillMd).toContain("Explicit Pruning Budget");
    expect(skillMd).toContain("## Business Rules");
    expect(skillMd).toContain("## 核心业务逻辑");
    expect(skillMd).toContain("## 前提与关键取舍");
    expect(skillMd).toContain("### 不可逆取舍");
    expect(skillMd).toContain("Blast Radius");
    expect(skillMd).toContain("ID | Rule | Requirement");
    expect(skillMd).toContain("编号 | 规则 | 核心要求");
    expect(skillMd).toContain("🟢 Added");
    expect(skillMd).toContain("🟡 Modified");
    expect(skillMd).toContain("🔴 Deleted");
    expect(skillMd).toContain("🟢 新增");
    expect(skillMd).toContain("🟡 修改");
    expect(skillMd).toContain("🔴 删除");
    expect(skillMd).toContain("Security & Permissions");
    expect(skillMd).toContain("Migration & Rollback");
    expect(skillMd).toContain("validate_draft.mjs");
    expect(skillMd).toContain("validate_design_trace.mjs");
    expect(skillMd).toContain("approve_design.mjs");
    expect(skillMd).toContain("Extracted Requirements (R1..Rn)");
    expect(skillMd).toContain("trace.json");
    expect(skillMd).toMatch(/Anti-Escape Handoff Gate|防逃逸/);
    expect(skillMd).toContain("skills/cw-build/SKILL.md");
    expect(skillMd).toContain("/cw-build");
    expect(skillMd).toContain("Design is locked. Next step: run /cw-build.");
    expect(skillMd).toContain("设计已锁定，下一步请执行 /cw-build。");
    expect(skillMd).toContain("CLI Arguments table");
    expect(skillMd).toContain("参数 | 作用 | 默认值");
    expect(skillMd).toContain("which stage's data it represents");
    expect(skillMd).not.toContain("fresh clean session");
    expect(skillMd).not.toContain("新开干净会话");
    expect(skillMd).not.toContain("Open Decisions");
    expect(skillMd).not.toContain("Reversible / Local Implementation Choices");

    const template = fs.readFileSync(
      path.resolve("skills/cw-design/assets/design-draft.md"),
      "utf8",
    );
    expect(template).toContain("Extracted Requirements (R1..Rn)");
    expect(template).toContain("| ID | Rule | Requirement |");
    expect(template).toContain("| `[D1]` |");
    expect(template).toContain("[EC1]");
    expect(template).toContain("[T1]");
    expect(template).toContain("## Business Rules");
    expect(template).toContain("### Core Rules");
    expect(template).toContain("### Product Edge Cases");
    expect(template).toContain("## Assumptions & Trade-offs");
    expect(template).toContain("### Assumptions");
    expect(template).toContain("### Irreversible Trade-offs");
    expect(template).toContain("## Architecture & Data");
    expect(template).toContain("### Blast Radius");
    expect(template).toContain("🟢 **Added**");
    expect(template).toContain("🟡 **Modified**");
    expect(template).toContain("🔴 **Deleted**");
    expect(template).not.toContain("Touch / Modify");
    expect(template).not.toContain("Prune / Retire");
    expect(template).toContain(
      "Agent Guardrails: Mechanical Details & File Layouts (Not Required for Human Review)",
    );
    expect(template).toContain("Option / Argument | Purpose | Default");
    expect(template).toContain("For each new data class / struct / record:");
    expect(template).toContain("which stage's data this represents");
    expect(template).not.toContain("Open Decisions");
    expect(template).not.toContain("Reversible / Local Implementation Choices");
    expect(template.indexOf("## Business Rules")).toBeLessThan(
      template.indexOf("## Assumptions & Trade-offs"),
    );
    expect(template.indexOf("## Assumptions & Trade-offs")).toBeLessThan(
      template.indexOf("## Architecture & Data"),
    );
  });

  it("configures TypeScript, Vitest, and Biome scripts in package.json", () => {
    const pkg = JSON.parse(fs.readFileSync(path.resolve("package.json"), "utf8"));
    expect(pkg.scripts["build:cw-design"]).toBe("tsc -p tsconfig.cw-design.json");
    expect(pkg.scripts.typecheck).toContain("tsc -p tsconfig.cw-design.json --noEmit");
    expect(pkg.scripts["lint:ts"]).toContain("biome check src/cw-design test/cw-design");
    expect(pkg.scripts["test:ts"]).toContain("vitest run");
    expect(pkg.scripts["test:ts"]).toContain("--sequence.shuffle.files");
    expect(pkg.scripts["test:ts"]).toContain("--sequence.shuffle.tests");
    expect(pkg.devDependencies["@biomejs/biome"]).toBeTruthy();
    expect(pkg.devDependencies.typescript).toBeTruthy();
    expect(pkg.devDependencies.vitest).toBeTruthy();
  });
});
