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

## Architecture & Data

\`\`\`ts
// Checks whether a request is permitted under the key's quota.
//   Input: apiKey = "api_123", nowMs = 1700000000000
//   Output: { allowed: true, remaining: 99 }
export function checkQuota(apiKey: string, nowMs: number): QuotaResult;
\`\`\`

### Blast Radius

- \`src/gateway/middleware.ts\` — invokes \`checkQuota\` before routing.

## Rules & Edge Cases

### Core Rules

- A depleted bucket must never allow a request before refill.

### Product Edge Cases

None — all externally observable edge cases are already locked by the spec.

## Assumptions & Trade-offs

### Assumptions

None — all prerequisites are explicitly locked by the spec.

### Irreversible Trade-offs

None — all decisions in this slice are reversible and fully specified.
`;

const tempDirs: string[] = [];

function createProjectWithDraft(sliceId: string, content = VALID_DRAFT) {
  const projectRoot = fs.mkdtempSync(path.join(os.tmpdir(), "cw-design-approve-"));
  tempDirs.push(projectRoot);
  const draftDir = path.join(projectRoot, ".cw", "slices", sliceId);
  fs.mkdirSync(draftDir, { recursive: true });
  const draftPath = path.join(draftDir, "design.md");
  fs.writeFileSync(draftPath, content, "utf8");
  return { projectRoot, draftPath };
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

    // --supersede without edits must fail
    const noop = spawnSync(process.execPath, [APPROVE_SCRIPT, draftPath, "--supersede"], {
      encoding: "utf8",
    });
    expect(noop.status).toBe(1);
    expect(noop.stderr).toMatch(/unchanged/i);

    // Simulate cw-build writing sibling keys and advancing status
    const statePath = path.join(projectRoot, ".cw", "state.json");
    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    state.slices["rate-limiter"].status = "implementing";
    state.slices["rate-limiter"].branch = "feat/implementation/rate-limiter";
    state.slices["rate-limiter"].verification = { result: "design_defect" };
    fs.writeFileSync(statePath, JSON.stringify(state, null, 2), "utf8");

    // Now edit draft and supersede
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

    expect(spawnSync(process.execPath, [APPROVE_SCRIPT, secondDraft]).status).toBe(0);
    const statePath = path.join(projectRoot, ".cw", "state.json");
    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(state.active_slice).toBe("slice-two");
    expect(Object.keys(state.slices).sort()).toEqual(["slice-one", "slice-two"]);

    // Malformed JSON
    fs.writeFileSync(statePath, "{ broken json", "utf8");
    const broken = spawnSync(process.execPath, [APPROVE_SCRIPT, secondDraft], { encoding: "utf8" });
    expect(broken.status).toBe(1);
    expect(fs.readFileSync(statePath, "utf8")).toBe("{ broken json");

    // Wrong schema_version
    fs.writeFileSync(statePath, JSON.stringify({ schema_version: 99, slices: {} }), "utf8");
    const wrongVer = spawnSync(process.execPath, [APPROVE_SCRIPT, secondDraft], {
      encoding: "utf8",
    });
    expect(wrongVer.status).toBe(1);
  });
});

describe("cw-design standalone skill assets & package contract", () => {
  it("ships SKILL.md and assets/design-draft.md with required bilingual headings and learnings path", () => {
    const skillMd = fs.readFileSync(path.resolve("skills/cw-design/SKILL.md"), "utf8");
    expect(skillMd).toContain("~/.config/cw/learnings/design.md");
    expect(skillMd).toContain("CW_LEARNINGS_DIR");
    expect(skillMd).toContain("cw-learn");
    expect(skillMd).toContain("Blast Radius");
    expect(skillMd).toContain("Security & Permissions");
    expect(skillMd).toContain("Migration & Rollback");
    expect(skillMd).toContain("validate_draft.mjs");
    expect(skillMd).toContain("approve_design.mjs");

    const template = fs.readFileSync(
      path.resolve("skills/cw-design/assets/design-draft.md"),
      "utf8",
    );
    expect(template).toContain("## Architecture & Data");
    expect(template).toContain("### Blast Radius");
    expect(template).toContain("### Core Rules");
    expect(template).toContain("### Product Edge Cases");
    expect(template).toContain("### Irreversible Trade-offs");
  });

  it("configures TypeScript, Vitest, and Biome scripts in package.json", () => {
    const pkg = JSON.parse(fs.readFileSync(path.resolve("package.json"), "utf8"));
    expect(pkg.scripts["build:cw-design"]).toBe("tsc -p tsconfig.cw-design.json");
    expect(pkg.scripts.typecheck).toContain("tsc -p tsconfig.cw-design.json --noEmit");
    expect(pkg.scripts["lint:ts"]).toContain("biome check src/cw-design test/cw-design");
    expect(pkg.scripts["test:ts"]).toBe("vitest run");
    expect(pkg.devDependencies["@biomejs/biome"]).toBeTruthy();
    expect(pkg.devDependencies.typescript).toBeTruthy();
    expect(pkg.devDependencies.vitest).toBeTruthy();
  });
});
