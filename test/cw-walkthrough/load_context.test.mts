import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { loadWalkthroughContext } from "../../src/cw-walkthrough/load_context.mts";

const CONTEXT_SCRIPT = path.resolve("skills/cw-walkthrough/scripts/load_context.mjs");

const tempDirs: string[] = [];

function initGitRepo(dir: string): string {
  execFileSync("git", ["init", "-b", "feat/rate-limiter"], { cwd: dir, stdio: "ignore" });
  execFileSync("git", ["config", "user.email", "test@example.com"], { cwd: dir, stdio: "ignore" });
  execFileSync("git", ["config", "user.name", "Test User"], { cwd: dir, stdio: "ignore" });
  fs.writeFileSync(path.join(dir, "rate_limiter.mts"), "export const limit = 10;\n", "utf8");
  execFileSync("git", ["add", "rate_limiter.mts"], { cwd: dir, stdio: "ignore" });
  execFileSync("git", ["commit", "-m", "implement rate limiter"], { cwd: dir, stdio: "ignore" });
  return execFileSync("git", ["rev-parse", "HEAD"], { cwd: dir, encoding: "utf8" }).trim();
}

function setupVerifiedProject(options?: {
  sliceId?: string;
  status?: string;
  withBuild?: boolean;
}) {
  const sliceId = options?.sliceId ?? "rate-limiter";
  const status = options?.status ?? "verified";
  const withBuild = options?.withBuild ?? true;

  const projectRoot = fs.mkdtempSync(path.join(os.tmpdir(), "cw-walkthrough-"));
  tempDirs.push(projectRoot);
  const head = initGitRepo(projectRoot);

  const sliceDir = path.join(projectRoot, ".cw", "slices", sliceId);
  fs.mkdirSync(sliceDir, { recursive: true });
  const designPath = path.join(sliceDir, "design.md");
  const buildDesignPath = path.join(sliceDir, "build-design.md");
  fs.writeFileSync(designPath, "# Token Bucket Rate Limiter\n", "utf8");
  if (withBuild) {
    fs.writeFileSync(buildDesignPath, "# Token Bucket Rate Limiter — Build Design\n", "utf8");
  }

  const statePath = path.join(projectRoot, ".cw", "state.json");
  const sliceEntry: Record<string, unknown> = {
    slice_id: sliceId,
    title: "Token Bucket Rate Limiter",
    status,
    design: {
      path: `.cw/slices/${sliceId}/design.md`,
      sha256: "0".repeat(64),
      revision: 1,
      approved_at: "2026-12-21T08:25:00.000Z",
      human_response: "Approved",
    },
  };
  if (withBuild) {
    sliceEntry.build = {
      base_commit: head,
      branch: "feat/rate-limiter",
      source_commit: head,
      changed_files: ["rate_limiter.mts"],
      build_design_path: `.cw/slices/${sliceId}/build-design.md`,
      test_commands: ["npm run test:ts"],
      coverage: { tested: 1, gaps: 0 },
      verified_at: "2026-12-21T15:10:00.000Z",
    };
  }

  fs.writeFileSync(
    statePath,
    `${JSON.stringify(
      {
        schema_version: 1,
        active_slice: sliceId,
        slices: { [sliceId]: sliceEntry },
      },
      null,
      2,
    )}\n`,
    "utf8",
  );

  return { projectRoot, sliceId, head, designPath, buildDesignPath, statePath };
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("loadWalkthroughContext (unit)", () => {
  it("returns structured context with drifted: false when HEAD matches source_commit", () => {
    const { projectRoot, head } = setupVerifiedProject();
    const ctx = loadWalkthroughContext({ targetPath: projectRoot });
    expect(ctx).toEqual({
      slice_id: "rate-limiter",
      title: "Token Bucket Rate Limiter",
      status: "verified",
      source_commit: head,
      head_commit: head,
      drifted: false,
      branch: "feat/rate-limiter",
      changed_files: ["rate_limiter.mts"],
      build_design_path: ".cw/slices/rate-limiter/build-design.md",
      test_commands: ["npm run test:ts"],
    });
  });

  it("derives projectRoot and sliceId from a canonical build-design.md or design.md path", () => {
    const { buildDesignPath, designPath, head } = setupVerifiedProject();
    const fromBuild = loadWalkthroughContext({ targetPath: buildDesignPath });
    expect(fromBuild.slice_id).toBe("rate-limiter");
    expect(fromBuild.source_commit).toBe(head);

    const fromDesign = loadWalkthroughContext({ targetPath: designPath });
    expect(fromDesign.slice_id).toBe("rate-limiter");
  });

  it("detects HEAD drift without failing and falls back branch on detached HEAD", () => {
    const { projectRoot, head } = setupVerifiedProject();
    fs.writeFileSync(path.join(projectRoot, "rate_limiter.mts"), "export const limit = 20;\n");
    execFileSync("git", ["add", "rate_limiter.mts"], { cwd: projectRoot, stdio: "ignore" });
    execFileSync("git", ["commit", "-m", "follow-up"], { cwd: projectRoot, stdio: "ignore" });
    const newHead = execFileSync("git", ["rev-parse", "HEAD"], {
      cwd: projectRoot,
      encoding: "utf8",
    }).trim();

    execFileSync("git", ["checkout", "--detach", newHead], { cwd: projectRoot, stdio: "ignore" });
    const ctx = loadWalkthroughContext({ targetPath: projectRoot, sliceId: "rate-limiter" });
    expect(ctx.drifted).toBe(true);
    expect(ctx.source_commit).toBe(head);
    expect(ctx.head_commit).toBe(newHead);
    expect(ctx.branch).toBe("feat/rate-limiter");
  });

  it("rejects symlink escape for build-design.md or design.md", () => {
    const { projectRoot, buildDesignPath } = setupVerifiedProject();
    const outsideDir = fs.mkdtempSync(path.join(os.tmpdir(), "cw-wt-outside-"));
    tempDirs.push(outsideDir);
    const outsideFile = path.join(outsideDir, "build-design.md");
    fs.writeFileSync(outsideFile, "# Outside\n", "utf8");
    fs.unlinkSync(buildDesignPath);
    fs.symlinkSync(outsideFile, buildDesignPath);

    expect(() => loadWalkthroughContext({ targetPath: projectRoot })).toThrow(/symlink|escape/i);
  });
});

describe("load_context.mjs (CLI acceptance)", () => {
  it("loads context from cwd when no path argument is supplied and outputs JSON with exit 0", () => {
    const { projectRoot, head } = setupVerifiedProject();
    const proc = spawnSync(process.execPath, [CONTEXT_SCRIPT], {
      cwd: projectRoot,
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    const output = JSON.parse(proc.stdout);
    expect(output.slice_id).toBe("rate-limiter");
    expect(output.drifted).toBe(false);
    expect(output.head_commit).toBe(head);
  });

  it("supports <project_root> --slice <id> and reports drifted: true when HEAD advanced", () => {
    const { projectRoot, head } = setupVerifiedProject();
    fs.writeFileSync(path.join(projectRoot, "extra.txt"), "hi\n", "utf8");
    execFileSync("git", ["add", "extra.txt"], { cwd: projectRoot, stdio: "ignore" });
    execFileSync("git", ["commit", "-m", "extra"], { cwd: projectRoot, stdio: "ignore" });

    const proc = spawnSync(
      process.execPath,
      [CONTEXT_SCRIPT, projectRoot, "--slice", "rate-limiter"],
      {
        encoding: "utf8",
      },
    );
    expect(proc.status).toBe(0);
    const output = JSON.parse(proc.stdout);
    expect(output.drifted).toBe(true);
    expect(output.source_commit).toBe(head);
    expect(output.head_commit).not.toBe(head);
  });

  it("executes normally and outputs JSON when invoked through a symlink path (dev:install scenario)", () => {
    const { projectRoot, head } = setupVerifiedProject();
    const symlinkDir = fs.mkdtempSync(path.join(os.tmpdir(), "cw-wt-symlink-"));
    tempDirs.push(symlinkDir);
    const symlinkPath = path.join(symlinkDir, "load_context.mjs");
    fs.symlinkSync(CONTEXT_SCRIPT, symlinkPath);

    const proc = spawnSync(process.execPath, [symlinkPath, projectRoot], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    const output = JSON.parse(proc.stdout);
    expect(output.slice_id).toBe("rate-limiter");
    expect(output.drifted).toBe(false);
    expect(output.head_commit).toBe(head);
  });

  it("fails with actionable stderr for unverified slice, missing/corrupt state.json, or non-git directory", () => {
    const unverified = setupVerifiedProject({
      sliceId: "draft-only",
      status: "design_approved",
      withBuild: false,
    });
    const resUnverified = spawnSync(
      process.execPath,
      [CONTEXT_SCRIPT, unverified.projectRoot, "--slice", "draft-only"],
      { encoding: "utf8" },
    );
    expect(resUnverified.status).toBe(1);
    expect(resUnverified.stderr).toContain("[cw-walkthrough:context] FAILED:");
    expect(resUnverified.stderr).toMatch(/source_commit|build_design_path/i);

    const noStateDir = fs.mkdtempSync(path.join(os.tmpdir(), "cw-wt-nostate-"));
    tempDirs.push(noStateDir);
    const resNoState = spawnSync(process.execPath, [CONTEXT_SCRIPT, noStateDir], {
      encoding: "utf8",
    });
    expect(resNoState.status).toBe(1);
    expect(resNoState.stderr).toContain("state.json");

    fs.writeFileSync(unverified.statePath, "{ broken", "utf8");
    expect(spawnSync(process.execPath, [CONTEXT_SCRIPT, unverified.projectRoot]).status).toBe(1);
  });
});

describe("cw-walkthrough standalone skill contract & read-only guarantee", () => {
  it("ships SKILL.md covering code-first Inline Peek, high-signal annotation whitelist, language calibration, drift git show, read-only rules, and removes duplicate L1 Structural Delta/Rulings", () => {
    const skillMd = fs.readFileSync(path.resolve("skills/cw-walkthrough/SKILL.md"), "utf8");
    expect(skillMd).toContain("load_context.mjs");
    expect(skillMd).toContain("Inline Peek");
    expect(skillMd).toContain("↳ Peek");
    expect(skillMd).toContain("<details>");
    expect(skillMd).toContain("// ↳");
    expect(skillMd).toContain("// !");
    expect(skillMd).toContain("TargetLang→FamiliarLang");
    expect(skillMd).toContain("Step Into");
    expect(skillMd).toContain("git show");
    expect(skillMd).toContain("drifted");
    expect(skillMd).toContain("~/.config/cw/learnings/walkthrough.md");
    expect(skillMd).toContain("CW_LEARNINGS_DIR");
    expect(skillMd).toContain("cw-learn");
    expect(skillMd).toMatch(/read-only|只读/i);
    expect(skillMd).toMatch(/walkthrough\.md/);
    expect(skillMd).not.toContain("Structural Delta");
    expect(skillMd).not.toContain("Rulings");
  });

  it("compiled load_context.mjs has zero external imports and zero file-write APIs", () => {
    const source = fs.readFileSync(CONTEXT_SCRIPT, "utf8");
    const imports = [...source.matchAll(/from\s+["']([^"']+)["']/g)].map((m) => m[1]);
    for (const spec of imports) {
      expect(spec.startsWith("node:")).toBe(true);
    }
    expect(source).not.toMatch(
      /\b(?:writeFileSync|appendFileSync|renameSync|rmSync|unlinkSync|mkdirSync)\b/,
    );
    expect(() => execFileSync(process.execPath, ["--check", CONTEXT_SCRIPT])).not.toThrow();
  });
});
