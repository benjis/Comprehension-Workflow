import { execFileSync, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { applyLearning, readLearning } from "../../src/cw-learn/learning_store.mts";

const STORE_SCRIPT = path.resolve("skills/cw-learn/scripts/learning_store.mjs");

const tempDirs: string[] = [];

function makeTempDir(prefix = "cw-learn-"): string {
  const dir = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), prefix)));
  tempDirs.push(dir);
  return dir;
}

function sha256(text: string): string {
  return crypto.createHash("sha256").update(Buffer.from(text, "utf8")).digest("hex");
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("learning_store (unit)", () => {
  it("reads a missing phase file as exists: false, sha256: null, content: ''", () => {
    const dir = path.join(makeTempDir(), "nested-learnings");
    const result = readLearning({ phase: "design", learningsDir: dir });
    expect(result).toEqual({
      phase: "design",
      path: path.join(dir, "design.md"),
      exists: false,
      sha256: null,
      content: "",
    });
  });

  it("creates missing directory, applies initial content with beforeSha256='none', updates with matching sha256, and allows retiring to empty", () => {
    const dir = path.join(makeTempDir(), "learnings");
    const initial = "# Design Learnings\n\n- Show concrete CLI output in Usage.\n";
    const first = applyLearning({
      phase: "design",
      beforeSha256: "none",
      content: initial,
      learningsDir: dir,
    });
    expect(first.phase).toBe("design");
    expect(first.sha256).toBe(sha256(initial));
    expect(fs.readFileSync(first.path, "utf8")).toBe(initial);

    const readBack = readLearning({ phase: "design", learningsDir: dir });
    expect(readBack.exists).toBe(true);
    expect(readBack.sha256).toBe(first.sha256);
    expect(readBack.content).toBe(initial);

    // Retire to empty content
    const retired = applyLearning({
      phase: "design",
      beforeSha256: first.sha256,
      content: "",
      learningsDir: dir,
    });
    expect(retired.sha256).toBe(sha256(""));
    expect(fs.readFileSync(retired.path, "utf8")).toBe("");
  });

  it("enforces optimistic concurrency lock when beforeSha256 mismatches or file existence disagrees", () => {
    const dir = makeTempDir();
    // File does not exist yet, but 64-char sha passed
    expect(() =>
      applyLearning({
        phase: "build",
        beforeSha256: "a".repeat(64),
        content: "# Build\n",
        learningsDir: dir,
      }),
    ).toThrow(/does not exist|none/i);

    const first = applyLearning({
      phase: "build",
      beforeSha256: "none",
      content: "# Build\n- Rule 1\n",
      learningsDir: dir,
    });

    // File exists, but 'none' passed
    expect(() =>
      applyLearning({
        phase: "build",
        beforeSha256: "none",
        content: "# Build\n- Rule 2\n",
        learningsDir: dir,
      }),
    ).toThrow(/already exists|before-sha256/i);

    // External modification causes sha mismatch
    fs.writeFileSync(first.path, "# Build\n- Edited externally\n", "utf8");
    expect(() =>
      applyLearning({
        phase: "build",
        beforeSha256: first.sha256,
        content: "# Build\n- Stale write\n",
        learningsDir: dir,
      }),
    ).toThrow(/concurrent modification|does not match/i);
  });

  it("rejects invalid phases, invalid beforeSha256 format, symlink escapes, and skill installation directory", () => {
    const dir = makeTempDir();
    expect(() => readLearning({ phase: "implementation" as "build", learningsDir: dir })).toThrow(
      /phase/i,
    );
    expect(() => readLearning({ phase: "../secret" as "design", learningsDir: dir })).toThrow(
      /phase/i,
    );
    expect(() =>
      applyLearning({
        phase: "design",
        beforeSha256: "not-a-sha",
        content: "# Design\n",
        learningsDir: dir,
      }),
    ).toThrow(/before-sha256/i);

    // Symlink escape outside learningsDir
    const outsideDir = makeTempDir("cw-learn-outside-");
    const outsideFile = path.join(outsideDir, "walkthrough.md");
    fs.writeFileSync(outsideFile, "# Outside\n", "utf8");
    fs.symlinkSync(outsideFile, path.join(dir, "walkthrough.md"));
    expect(() => readLearning({ phase: "walkthrough", learningsDir: dir })).toThrow(
      /symlink|escape/i,
    );
    expect(() =>
      applyLearning({
        phase: "walkthrough",
        beforeSha256: sha256("# Outside\n"),
        content: "# Hacked\n",
        learningsDir: dir,
      }),
    ).toThrow(/symlink|escape/i);

    // Reject writing inside skills/cw-learn installation root
    const skillInstallDir = path.resolve("skills/cw-learn");
    expect(() => readLearning({ phase: "design", learningsDir: skillInstallDir })).toThrow(
      /installation|outside/i,
    );
  });
});

describe("learning_store.mjs (CLI acceptance)", () => {
  it("supports CW_LEARNINGS_DIR for read and apply via stdin, and exits 1 on concurrent modification", () => {
    const dir = path.join(makeTempDir(), "custom-learnings");
    const env = { ...process.env, CW_LEARNINGS_DIR: dir };

    const r1 = spawnSync(process.execPath, [STORE_SCRIPT, "read", "--phase", "design"], {
      env,
      encoding: "utf8",
    });
    expect(r1.status).toBe(0);
    const parsed1 = JSON.parse(r1.stdout);
    expect(parsed1.exists).toBe(false);
    expect(parsed1.path).toBe(path.join(dir, "design.md"));

    const body = "# Design Learnings\n\n- Keep examples concrete.\n";
    const a1 = spawnSync(
      process.execPath,
      [STORE_SCRIPT, "apply", "--phase", "design", "--before-sha256", "none"],
      { env, input: body, encoding: "utf8" },
    );
    expect(a1.status).toBe(0);
    const applied = JSON.parse(a1.stdout);
    expect(applied.sha256).toBe(sha256(body));

    // Concurrent edit on disk
    fs.writeFileSync(path.join(dir, "design.md"), "# Design Learnings\n- Manual edit\n", "utf8");
    const conflict = spawnSync(
      process.execPath,
      [STORE_SCRIPT, "apply", "--phase", "design", "--before-sha256", applied.sha256],
      { env, input: "# Design Learnings\n- Stale\n", encoding: "utf8" },
    );
    expect(conflict.status).toBe(1);
    expect(conflict.stderr).toContain("[cw-learn:store] FAILED:");
    expect(conflict.stderr).toMatch(/concurrent modification/i);
  });
});

describe("cw-learn skill contract, cross-skill sync, and zero-dependency scripts", () => {
  it("ships skills/cw-learn/SKILL.md covering filter, 5-level priority, skeleton guardrails, 5 ops, and explicit human Diff auth", () => {
    const skillMd = fs.readFileSync(path.resolve("skills/cw-learn/SKILL.md"), "utf8");
    expect(skillMd).toContain("learning_store.mjs");
    expect(skillMd).toContain("~/.config/cw/learnings/");
    expect(skillMd).toContain("CW_LEARNINGS_DIR");
    expect(skillMd).toContain("add");
    expect(skillMd).toContain("clarify");
    expect(skillMd).toContain("replace");
    expect(skillMd).toContain("consolidate");
    expect(skillMd).toContain("retire");
    expect(skillMd).toContain("Accept");
    expect(skillMd).toContain("Design Patterns");
  });

  it("syncs cw-design, cw-build, and cw-walkthrough SKILL.md to learnings + CW_LEARNINGS_DIR with gentle cw-learn hook", () => {
    const files: Array<[string, string]> = [
      ["skills/cw-design/SKILL.md", "~/.config/cw/learnings/design.md"],
      ["skills/cw-build/SKILL.md", "~/.config/cw/learnings/build.md"],
      ["skills/cw-walkthrough/SKILL.md", "~/.config/cw/learnings/walkthrough.md"],
    ];

    for (const [relPath, expectedDefault] of files) {
      const content = fs.readFileSync(path.resolve(relPath), "utf8");
      expect(content).toContain(expectedDefault);
      expect(content).toContain("CW_LEARNINGS_DIR");
      expect(content).toContain("cw-learn");
      expect(content).not.toContain("CW_PERSONAL_POLICY_DIR");
      expect(content).not.toContain("~/.config/cw/policies/");
    }
  });

  it("compiled learning_store.mjs has zero external imports and passes node --check", () => {
    const source = fs.readFileSync(STORE_SCRIPT, "utf8");
    const imports = [...source.matchAll(/from\s+["']([^"']+)["']/g)].map((m) => m[1]);
    for (const spec of imports) {
      expect(spec.startsWith("node:")).toBe(true);
    }
    expect(() => execFileSync(process.execPath, ["--check", STORE_SCRIPT])).not.toThrow();
  });
});
