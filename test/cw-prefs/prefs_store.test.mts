import { execFileSync, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { applyPrefs, readPrefs } from "../../src/cw-prefs/prefs_store.mts";

const STORE_SCRIPT = path.resolve("skills/cw-prefs/scripts/prefs_store.mjs");

const tempDirs: string[] = [];

function makeTempDir(prefix = "cw-prefs-"): string {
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

describe("prefs_store (unit)", () => {
  it("reads a missing phase file as exists: false, sha256: null, content: ''", () => {
    const dir = path.join(makeTempDir(), "nested-prefs");
    const result = readPrefs({ phase: "design", prefsDir: dir });
    expect(result).toEqual({
      phase: "design",
      path: path.join(dir, "design.md"),
      exists: false,
      sha256: null,
      content: "",
    });
  });

  it("creates missing directory, applies initial content with beforeSha256='none', updates with matching sha256, and allows retiring to empty", () => {
    const dir = path.join(makeTempDir(), "prefs");
    const initial = "# Design Preferences\n\n- Show concrete CLI output in Usage.\n";
    const first = applyPrefs({
      phase: "design",
      beforeSha256: "none",
      content: initial,
      prefsDir: dir,
    });
    expect(first.phase).toBe("design");
    expect(first.sha256).toBe(sha256(initial));
    expect(fs.readFileSync(first.path, "utf8")).toBe(initial);

    const readBack = readPrefs({ phase: "design", prefsDir: dir });
    expect(readBack.exists).toBe(true);
    expect(readBack.sha256).toBe(first.sha256);
    expect(readBack.content).toBe(initial);

    // Retire to empty content
    const retired = applyPrefs({
      phase: "design",
      beforeSha256: first.sha256,
      content: "",
      prefsDir: dir,
    });
    expect(retired.sha256).toBe(sha256(""));
    expect(fs.readFileSync(retired.path, "utf8")).toBe("");
  });

  it("enforces optimistic concurrency lock when beforeSha256 mismatches or file existence disagrees", () => {
    const dir = makeTempDir();
    // File does not exist yet, but 64-char sha passed
    expect(() =>
      applyPrefs({
        phase: "build",
        beforeSha256: "a".repeat(64),
        content: "# Build\n",
        prefsDir: dir,
      }),
    ).toThrow(/does not exist|none/i);

    const first = applyPrefs({
      phase: "build",
      beforeSha256: "none",
      content: "# Build\n- Rule 1\n",
      prefsDir: dir,
    });

    // File exists, but 'none' passed
    expect(() =>
      applyPrefs({
        phase: "build",
        beforeSha256: "none",
        content: "# Build\n- Rule 2\n",
        prefsDir: dir,
      }),
    ).toThrow(/already exists|before-sha256/i);

    // External modification causes sha mismatch
    fs.writeFileSync(first.path, "# Build\n- Edited externally\n", "utf8");
    expect(() =>
      applyPrefs({
        phase: "build",
        beforeSha256: first.sha256,
        content: "# Build\n- Stale write\n",
        prefsDir: dir,
      }),
    ).toThrow(/concurrent modification|does not match/i);
  });

  it("rejects invalid phases, invalid beforeSha256 format, symlink escapes, and skill installation directory", () => {
    const dir = makeTempDir();
    expect(() => readPrefs({ phase: "implementation" as "build", prefsDir: dir })).toThrow(
      /phase/i,
    );
    expect(() => readPrefs({ phase: "../secret" as "design", prefsDir: dir })).toThrow(/phase/i);
    expect(() =>
      applyPrefs({
        phase: "design",
        beforeSha256: "not-a-sha",
        content: "# Design\n",
        prefsDir: dir,
      }),
    ).toThrow(/before-sha256/i);

    // Symlink escape outside prefsDir
    const outsideDir = makeTempDir("cw-prefs-outside-");
    const outsideFile = path.join(outsideDir, "walkthrough.md");
    fs.writeFileSync(outsideFile, "# Outside\n", "utf8");
    fs.symlinkSync(outsideFile, path.join(dir, "walkthrough.md"));
    expect(() => readPrefs({ phase: "walkthrough", prefsDir: dir })).toThrow(/symlink|escape/i);
    expect(() =>
      applyPrefs({
        phase: "walkthrough",
        beforeSha256: sha256("# Outside\n"),
        content: "# Hacked\n",
        prefsDir: dir,
      }),
    ).toThrow(/symlink|escape/i);

    // Reject writing inside skills/cw-prefs installation root
    const skillInstallDir = path.resolve("skills/cw-prefs");
    expect(() => readPrefs({ phase: "design", prefsDir: skillInstallDir })).toThrow(
      /installation|outside/i,
    );
  });
});

describe("prefs_store.mjs (CLI acceptance)", () => {
  it("supports CW_PREFS_DIR for read and apply via stdin, and exits 1 on concurrent modification", () => {
    const dir = path.join(makeTempDir(), "custom-prefs");
    const env = { ...process.env, CW_PREFS_DIR: dir };

    const r1 = spawnSync(process.execPath, [STORE_SCRIPT, "read", "--phase", "design"], {
      env,
      encoding: "utf8",
    });
    expect(r1.status).toBe(0);
    const parsed1 = JSON.parse(r1.stdout);
    expect(parsed1.exists).toBe(false);
    expect(parsed1.path).toBe(path.join(dir, "design.md"));

    const body = "# Design Preferences\n\n- Keep examples concrete.\n";
    const a1 = spawnSync(
      process.execPath,
      [STORE_SCRIPT, "apply", "--phase", "design", "--before-sha256", "none"],
      { env, input: body, encoding: "utf8" },
    );
    expect(a1.status).toBe(0);
    const applied = JSON.parse(a1.stdout);
    expect(applied.sha256).toBe(sha256(body));

    // Concurrent edit on disk
    fs.writeFileSync(path.join(dir, "design.md"), "# Design Preferences\n- Manual edit\n", "utf8");
    const conflict = spawnSync(
      process.execPath,
      [STORE_SCRIPT, "apply", "--phase", "design", "--before-sha256", applied.sha256],
      { env, input: "# Design Preferences\n- Stale\n", encoding: "utf8" },
    );
    expect(conflict.status).toBe(1);
    expect(conflict.stderr).toContain("[cw-prefs:store] FAILED:");
    expect(conflict.stderr).toMatch(/concurrent modification/i);
  });
});

describe("cw-prefs skill contract, cross-skill sync, and zero-dependency scripts", () => {
  it("ships skills/cw-prefs/SKILL.md covering filter, 5-level priority, skeleton guardrails, 5 ops, and explicit human Diff auth", () => {
    const skillMd = fs.readFileSync(path.resolve("skills/cw-prefs/SKILL.md"), "utf8");
    expect(skillMd).toContain("prefs_store.mjs");
    expect(skillMd).toContain("~/.config/cw/prefs/");
    expect(skillMd).toContain("CW_PREFS_DIR");
    expect(skillMd).toContain("add");
    expect(skillMd).toContain("clarify");
    expect(skillMd).toContain("replace");
    expect(skillMd).toContain("consolidate");
    expect(skillMd).toContain("retire");
    expect(skillMd).toContain("Accept");
    expect(skillMd).toContain("Design Patterns");
  });

  it("syncs cw-design, cw-build, and cw-walkthrough SKILL.md to prefs + CW_PREFS_DIR with gentle cw-prefs hook", () => {
    const files: Array<[string, string]> = [
      ["skills/cw-design/SKILL.md", "~/.config/cw/prefs/design.md"],
      ["skills/cw-build/SKILL.md", "~/.config/cw/prefs/build.md"],
      ["skills/cw-walkthrough/SKILL.md", "~/.config/cw/prefs/walkthrough.md"],
    ];

    for (const [relPath, expectedDefault] of files) {
      const content = fs.readFileSync(path.resolve(relPath), "utf8");
      expect(content).toContain(expectedDefault);
      expect(content).toContain("CW_PREFS_DIR");
      expect(content).toContain("cw-prefs");
      expect(content).not.toContain("CW_LEARNINGS_DIR");
      expect(content).not.toContain("~/.config/cw/learnings/");
      expect(content).not.toContain("cw-learn");
    }
  });

  it("compiled prefs_store.mjs has zero external imports and passes node --check", () => {
    const source = fs.readFileSync(STORE_SCRIPT, "utf8");
    const imports = [...source.matchAll(/from\s+["']([^"']+)["']/g)].map((m) => m[1]);
    for (const spec of imports) {
      expect(spec.startsWith("node:")).toBe(true);
    }
    expect(() => execFileSync(process.execPath, ["--check", STORE_SCRIPT])).not.toThrow();
  });
});
