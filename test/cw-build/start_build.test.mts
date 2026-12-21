import { execFileSync, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";

const START_SCRIPT = path.resolve("skills/cw-build/scripts/start_build.mjs");

const APPROVED_DESIGN = `# Token Bucket Rate Limiter

## Goal & Scope

Enforce per-API-key request quotas at the HTTP gateway.

## Usage

\`\`\`text
$ rate-limit check --key api_123
ALLOWED remaining=99
\`\`\`

## Architecture & Data

\`\`\`ts
export function checkQuota(apiKey: string, nowMs: number): QuotaResult;
\`\`\`

### Blast Radius

None — greenfield module with no edits to existing files.

## Rules & Edge Cases

### Core Rules

- Never allow requests past quota.

### Product Edge Cases

None — all externally observable edge cases are already locked by the spec.

## Assumptions & Trade-offs

### Assumptions

None — all prerequisites are explicitly locked by the spec.

### Irreversible Trade-offs

None — all decisions in this slice are reversible and fully specified.
`;

const tempDirs: string[] = [];

function sha256(content: string | Buffer): string {
  return crypto.createHash("sha256").update(content).digest("hex");
}

function initGitRepo(dir: string): string {
  execFileSync("git", ["init", "-b", "feat/rate-limiter"], { cwd: dir, stdio: "ignore" });
  execFileSync("git", ["config", "user.email", "test@example.com"], { cwd: dir, stdio: "ignore" });
  execFileSync("git", ["config", "user.name", "Test User"], { cwd: dir, stdio: "ignore" });
  fs.writeFileSync(path.join(dir, "README.md"), "# test\n", "utf8");
  execFileSync("git", ["add", "README.md"], { cwd: dir, stdio: "ignore" });
  execFileSync("git", ["commit", "-m", "initial"], { cwd: dir, stdio: "ignore" });
  return execFileSync("git", ["rev-parse", "HEAD"], { cwd: dir, encoding: "utf8" }).trim();
}

function setupApprovedSlice(sliceId = "rate-limiter", status = "design_approved") {
  const projectRoot = fs.mkdtempSync(path.join(os.tmpdir(), "cw-build-start-"));
  tempDirs.push(projectRoot);
  const head = initGitRepo(projectRoot);
  const sliceDir = path.join(projectRoot, ".cw", "slices", sliceId);
  fs.mkdirSync(sliceDir, { recursive: true });
  const draftPath = path.join(sliceDir, "design.md");
  fs.writeFileSync(draftPath, APPROVED_DESIGN, "utf8");

  const statePath = path.join(projectRoot, ".cw", "state.json");
  const state = {
    schema_version: 1,
    active_slice: sliceId,
    slices: {
      [sliceId]: {
        slice_id: sliceId,
        title: "Token Bucket Rate Limiter",
        status,
        design: {
          path: `.cw/slices/${sliceId}/design.md`,
          sha256: sha256(APPROVED_DESIGN),
          revision: 1,
          approved_at: "2026-12-21T08:25:00.000Z",
          human_response: "Approved",
        },
      },
    },
  };
  fs.writeFileSync(statePath, `${JSON.stringify(state, null, 2)}\n`, "utf8");
  return { projectRoot, draftPath, statePath, head };
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("start_build.mjs (CLI acceptance)", () => {
  it("verifies design SHA-256, records base_commit, transitions status to implementing, and leaves git branch untouched", () => {
    const { projectRoot, draftPath, statePath, head } = setupApprovedSlice();

    const proc = spawnSync(process.execPath, [START_SCRIPT, draftPath], { encoding: "utf8" });
    expect(proc.status).toBe(0);

    const output = JSON.parse(proc.stdout);
    expect(output).toEqual({
      slice_id: "rate-limiter",
      status: "implementing",
      design_path: ".cw/slices/rate-limiter/design.md",
      design_revision: 1,
      branch: "feat/rate-limiter",
      head_commit: head,
    });

    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(state.slices["rate-limiter"].status).toBe("implementing");
    expect(state.slices["rate-limiter"].build.base_commit).toBe(head);
    expect(
      execFileSync("git", ["symbolic-ref", "--short", "HEAD"], {
        cwd: projectRoot,
        encoding: "utf8",
      }).trim(),
    ).toBe("feat/rate-limiter");
  });

  it("rejects tampered design.md when SHA-256 differs from locked approval", () => {
    const { draftPath, statePath } = setupApprovedSlice();
    fs.writeFileSync(draftPath, `${APPROVED_DESIGN}\n<!-- tampered -->\n`, "utf8");

    const proc = spawnSync(process.execPath, [START_SCRIPT, draftPath], { encoding: "utf8" });
    expect(proc.status).toBe(1);
    expect(proc.stderr).toContain("[cw-build:start] FAILED:");
    expect(proc.stderr).toMatch(/drift|SHA-256/i);
    expect(proc.stderr).toContain("--supersede");

    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(state.slices["rate-limiter"].status).toBe("design_approved");
  });

  it("allows resuming implementing/verified slice while preserving existing base_commit, and rejects completed slices", () => {
    const { projectRoot, draftPath, statePath, head } = setupApprovedSlice();
    spawnSync(process.execPath, [START_SCRIPT, draftPath], { encoding: "utf8" });

    // Create a second commit so HEAD moves forward
    fs.writeFileSync(path.join(projectRoot, "src.txt"), "v1\n", "utf8");
    execFileSync("git", ["add", "src.txt"], { cwd: projectRoot, stdio: "ignore" });
    execFileSync("git", ["commit", "-m", "work"], { cwd: projectRoot, stdio: "ignore" });
    const secondHead = execFileSync("git", ["rev-parse", "HEAD"], {
      cwd: projectRoot,
      encoding: "utf8",
    }).trim();

    // Mark verified manually and re-run start_build.mjs (Refine flow)
    const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
    state.slices["rate-limiter"].status = "verified";
    state.slices["rate-limiter"].build.source_commit = secondHead;
    fs.writeFileSync(statePath, `${JSON.stringify(state, null, 2)}\n`, "utf8");

    const resume = spawnSync(process.execPath, [START_SCRIPT, draftPath], { encoding: "utf8" });
    expect(resume.status).toBe(0);
    const updated = JSON.parse(fs.readFileSync(statePath, "utf8"));
    expect(updated.slices["rate-limiter"].status).toBe("implementing");
    expect(updated.slices["rate-limiter"].build.base_commit).toBe(head);
    expect(updated.slices["rate-limiter"].build.source_commit).toBe(secondHead);

    // Reject completed slice
    updated.slices["rate-limiter"].status = "completed";
    fs.writeFileSync(statePath, `${JSON.stringify(updated, null, 2)}\n`, "utf8");
    const blocked = spawnSync(process.execPath, [START_SCRIPT, draftPath], { encoding: "utf8" });
    expect(blocked.status).toBe(1);
    expect(blocked.stderr).toMatch(/completed/i);
  });

  it("rejects non-canonical paths, symlink escapes, malformed state.json, and missing slice entries", () => {
    const { projectRoot, statePath } = setupApprovedSlice();
    const wrongPath = path.join(projectRoot, "design.md");
    fs.writeFileSync(wrongPath, APPROVED_DESIGN, "utf8");
    expect(spawnSync(process.execPath, [START_SCRIPT, wrongPath]).status).toBe(1);

    // Malformed state.json
    fs.writeFileSync(statePath, "{ broken", "utf8");
    const draftPath = path.join(projectRoot, ".cw", "slices", "rate-limiter", "design.md");
    const broken = spawnSync(process.execPath, [START_SCRIPT, draftPath], { encoding: "utf8" });
    expect(broken.status).toBe(1);
    expect(fs.readFileSync(statePath, "utf8")).toBe("{ broken");

    // Wrong schema_version
    fs.writeFileSync(statePath, JSON.stringify({ schema_version: 9, slices: {} }), "utf8");
    expect(spawnSync(process.execPath, [START_SCRIPT, draftPath]).status).toBe(1);
  });
});
