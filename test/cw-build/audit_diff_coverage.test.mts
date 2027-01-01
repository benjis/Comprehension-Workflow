import { execFileSync, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import {
  normalizeCoveragePath,
  parseCoverageJsonUncovered,
  parseLcovUncovered,
} from "../../src/cw-build/audit_diff_coverage.mts";

const AUDIT_SCRIPT = path.resolve("skills/cw-build/scripts/audit_diff_coverage.mjs");
const tempDirs: string[] = [];

function runGit(cwd: string, args: string[]): string {
  return execFileSync("git", args, {
    cwd,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  }).trim();
}

function setupRepoWithApprovedSlice(): {
  projectRoot: string;
  designPath: string;
} {
  const projectRoot = fs.mkdtempSync(path.join(os.tmpdir(), "cw-diff-cov-"));
  tempDirs.push(projectRoot);

  runGit(projectRoot, ["init", "-b", "main"]);
  runGit(projectRoot, ["config", "user.email", "test@example.com"]);
  runGit(projectRoot, ["config", "user.name", "CW Test"]);

  fs.mkdirSync(path.join(projectRoot, "src"), { recursive: true });
  fs.writeFileSync(path.join(projectRoot, "src", "seed.ts"), "export const seed = 1;\n", "utf8");
  runGit(projectRoot, ["add", "-A"]);
  runGit(projectRoot, ["commit", "-m", "initial"]);
  const baseCommit = runGit(projectRoot, ["rev-parse", "HEAD"]);

  const sliceDir = path.join(projectRoot, ".cw", "slices", "diff-cov");
  fs.mkdirSync(sliceDir, { recursive: true });
  const designContent = "# Diff Coverage Demo\n";
  const designPath = path.join(sliceDir, "design.md");
  fs.writeFileSync(designPath, designContent, "utf8");

  const designSha = crypto
    .createHash("sha256")
    .update(Buffer.from(designContent, "utf8"))
    .digest("hex");
  fs.writeFileSync(
    path.join(projectRoot, ".cw", "state.json"),
    JSON.stringify(
      {
        schema_version: 1,
        active_slice: "diff-cov",
        slices: {
          "diff-cov": {
            slice_id: "diff-cov",
            title: "Diff Coverage Demo",
            status: "implementing",
            design: {
              path: ".cw/slices/diff-cov/design.md",
              sha256: designSha,
              revision: 1,
              approved_at: "2026-01-01T00:00:00.000Z",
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
    ),
    "utf8",
  );

  return { projectRoot, designPath };
}

afterEach(() => {
  while (tempDirs.length > 0) {
    const dir = tempDirs.pop();
    if (dir !== undefined) {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  }
});

describe("audit_diff_coverage (unit)", () => {
  it("normalizes absolute, relative, leading-dot, and backslash SF paths to repo-relative POSIX paths", () => {
    const root = "/tmp/my-project";
    expect(normalizeCoveragePath("/tmp/my-project/app/models/order.rb", root)).toBe(
      "app/models/order.rb",
    );
    expect(normalizeCoveragePath("./src/billing/refund.py", root)).toBe("src/billing/refund.py");
    expect(normalizeCoveragePath("src\\core\\engine.ts", root)).toBe("src/core/engine.ts");
  });

  it("parses LCOV BRDA (0 and -) and falls back to DA when no BRDA records exist", () => {
    const root = "/repo";
    const lcov = [
      "SF:/repo/app/proration.rb",
      "BRDA:10,0,0,1",
      "BRDA:10,0,1,0",
      "BRDA:14,1,0,-",
      "DA:10,1",
      "DA:14,0",
      "end_of_record",
      "SF:./pkg/line_only.py",
      "DA:5,1",
      "DA:8,0",
      "end_of_record",
    ].join("\n");

    const parsed = parseLcovUncovered(lcov, root);
    expect(Array.from(parsed.get("app/proration.rb") ?? []).sort((a, b) => a - b)).toEqual([
      10, 14,
    ]);
    expect(Array.from(parsed.get("pkg/line_only.py") ?? [])).toEqual([8]);
  });

  it("parses V8/Istanbul coverage-final.json uncovered branch lines", () => {
    const root = "/repo";
    const json = JSON.stringify({
      "/repo/src/calc.ts": {
        path: "/repo/src/calc.ts",
        branchMap: {
          "0": {
            loc: { start: { line: 4 } },
            locations: [{ start: { line: 4 } }, { start: { line: 6 } }],
          },
        },
        b: { "0": [3, 0] },
      },
    });
    const parsed = parseCoverageJsonUncovered(json, root);
    expect(Array.from(parsed.get("src/calc.ts") ?? [])).toEqual([6]);
  });
});

describe("audit_diff_coverage.mjs (CLI acceptance)", () => {
  it("degrades gracefully with status skipped and exit 0 when no coverage file exists", () => {
    const { designPath } = setupRepoWithApprovedSlice();
    const proc = spawnSync(process.execPath, [AUDIT_SCRIPT, designPath], { encoding: "utf8" });
    expect(proc.status).toBe(0);
    expect(proc.stderr).toContain("[cw-build:diff-coverage] SKIPPED");
    const report = JSON.parse(proc.stdout);
    expect(report.ok).toBe(true);
    expect(report.status).toBe("skipped");
    expect(report.requirement_gaps).toEqual([]);
  });

  it("triages LCOV uncovered diff branches into requirement_gaps, exempt_defensive, and suspected_scope_creep", () => {
    const { projectRoot, designPath } = setupRepoWithApprovedSlice();

    // Create 2 changed files: one requirement-linked (with real gap + defensive guard), one unlinked (scope creep)
    fs.writeFileSync(
      path.join(projectRoot, "src", "core.ts"),
      [
        "export function handle(mode: 'a' | 'b'): number {",
        "  if (mode === 'a') return 1;",
        "  if (mode === 'b') return 2;",
        "  return assertNever(mode);",
        "}",
        "",
      ].join("\n"),
      "utf8",
    );
    fs.writeFileSync(
      path.join(projectRoot, "src", "extra.py"),
      [
        "def bonus(flag):",
        "    if flag:",
        "        return 42",
        "    return 0  # pragma: no cover",
        "",
      ].join("\n"),
      "utf8",
    );
    runGit(projectRoot, ["add", "-A"]);
    runGit(projectRoot, ["commit", "-m", "add core and extra"]);

    // Trace links only src/core.ts#handle to D1
    const tracePath = path.join(projectRoot, ".cw", "slices", "diff-cov", "trace.build.tmp.json");
    fs.writeFileSync(
      tracePath,
      JSON.stringify(
        {
          schemaVersion: 1,
          slice: "diff-cov",
          nodes: [
            { id: "R1", type: "requirement", kind: "business", summary: "Handle modes" },
            { id: "D1", type: "design", kind: "rule", origin: "design", summary: "Mode dispatch" },
            { id: "C1", type: "code", kind: "symbol", anchor: "src/core.ts#handle" },
          ],
          edges: [
            { from: "R1", to: "D1", relation: "realized_by" },
            { from: "D1", to: "C1", relation: "implemented_by" },
          ],
        },
        null,
        2,
      ),
      "utf8",
    );

    // LCOV uses absolute path for core.ts and relative ./ path for extra.py
    const realRoot = fs.realpathSync(projectRoot);
    fs.mkdirSync(path.join(projectRoot, "coverage"), { recursive: true });
    fs.writeFileSync(
      path.join(projectRoot, "coverage", "lcov.info"),
      [
        `SF:${realRoot}/src/core.ts`,
        "BRDA:2,0,0,1",
        "BRDA:3,1,0,0",
        "BRDA:4,2,0,0",
        "end_of_record",
        "SF:./src/extra.py",
        "BRDA:3,0,0,0",
        "BRDA:4,1,0,0",
        "end_of_record",
      ].join("\n"),
      "utf8",
    );

    const proc = spawnSync(process.execPath, [AUDIT_SCRIPT, designPath, "--trace", tracePath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(1);
    const report = JSON.parse(proc.stdout);
    expect(report.ok).toBe(false);
    expect(report.status).toBe("audited");
    expect(report.format).toBe("lcov");

    // Line 3 of core.ts -> requirement_gap
    expect(
      report.requirement_gaps.map((f: { file: string; line: number }) => `${f.file}:${f.line}`),
    ).toEqual(["src/core.ts:3"]);
    // Line 4 of core.ts (assertNever) and line 4 of extra.py (pragma: no cover) -> exempt_defensive
    expect(
      report.exempt_defensive.map((f: { file: string; line: number }) => `${f.file}:${f.line}`),
    ).toEqual(["src/core.ts:4", "src/extra.py:4"]);
    // Line 3 of extra.py (unlinked to trace) -> suspected_scope_creep
    expect(
      report.suspected_scope_creep.map(
        (f: { file: string; line: number }) => `${f.file}:${f.line}`,
      ),
    ).toEqual(["src/extra.py:3"]);
  });

  it("supports V8/Istanbul --coverage-json and exits 0 when no requirement gaps exist", () => {
    const { projectRoot, designPath } = setupRepoWithApprovedSlice();
    fs.writeFileSync(
      path.join(projectRoot, "src", "clean.ts"),
      ["export function ok(v: number): number {", "  return v > 0 ? v : 0;", "}", ""].join("\n"),
      "utf8",
    );
    runGit(projectRoot, ["add", "-A"]);
    runGit(projectRoot, ["commit", "-m", "add clean"]);

    const covJsonPath = path.join(projectRoot, "coverage", "coverage-final.json");
    fs.mkdirSync(path.dirname(covJsonPath), { recursive: true });
    fs.writeFileSync(
      covJsonPath,
      JSON.stringify({
        [path.join(projectRoot, "src", "clean.ts")]: {
          path: path.join(projectRoot, "src", "clean.ts"),
          branchMap: {
            "0": {
              loc: { start: { line: 2 } },
              locations: [{ start: { line: 2 } }, { start: { line: 2 } }],
            },
          },
          b: { "0": [2, 1] },
        },
      }),
      "utf8",
    );

    const proc = spawnSync(
      process.execPath,
      [AUDIT_SCRIPT, designPath, "--coverage-json", covJsonPath],
      { encoding: "utf8" },
    );
    expect(proc.status).toBe(0);
    const report = JSON.parse(proc.stdout);
    expect(report.ok).toBe(true);
    expect(report.format).toBe("json");
    expect(report.requirement_gaps).toEqual([]);
  });
});
