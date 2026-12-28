import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";

const INSTALL_SCRIPT = path.resolve("scripts/dev-install.mjs");
const UNINSTALL_SCRIPT = path.resolve("scripts/dev-uninstall.mjs");
const SKILL_SUFFIXES = [
  "discover",
  "slices",
  "design",
  "build",
  "walkthrough",
  "prefs",
  "dumb-it-down",
];

const tempDirs: string[] = [];

function makeTempProject(): string {
  const dir = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "cw-dev-install-test-")));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("scripts/dev-install.mjs & scripts/dev-uninstall.mjs", () => {
  it("installs all 7 skills with default cw-dev- prefix, rewrites SKILL.md name, writes DEV-BUILD, and uninstalls cleanly", () => {
    const project = makeTempProject();

    const install = spawnSync(process.execPath, [INSTALL_SCRIPT, project, "--skip-build"], {
      encoding: "utf8",
    });
    expect(install.status).toBe(0);
    expect(install.stdout).toContain("cw-dev-design");
    expect(install.stdout).toContain("cw-dev-dumb-it-down");

    for (const suffix of SKILL_SUFFIXES) {
      const skillDir = path.join(project, ".agents", "skills", `cw-dev-${suffix}`);
      const skillMd = fs.readFileSync(path.join(skillDir, "SKILL.md"), "utf8");
      expect(skillMd).toMatch(new RegExp(`^name:\\s*cw-dev-${suffix}$`, "m"));

      const devBuild = JSON.parse(fs.readFileSync(path.join(skillDir, "DEV-BUILD"), "utf8"));
      expect(devBuild.skill).toBe(`cw-dev-${suffix}`);
      expect(typeof devBuild.version).toBe("string");
      expect(typeof devBuild.source_commit).toBe("string");
      expect(typeof devBuild.working_tree_dirty).toBe("boolean");
      expect(typeof devBuild.installed_at).toBe("string");
    }

    const uninstall = spawnSync(process.execPath, [UNINSTALL_SCRIPT, project], {
      encoding: "utf8",
    });
    expect(uninstall.status).toBe(0);
    for (const suffix of SKILL_SUFFIXES) {
      expect(fs.existsSync(path.join(project, ".agents", "skills", `cw-dev-${suffix}`))).toBe(
        false,
      );
    }
  });

  it("supports custom --prefix and never overwrites or removes non-DEV-BUILD directories", () => {
    const project = makeTempProject();
    const customDir = path.join(project, ".agents", "skills", "exp-design");
    fs.mkdirSync(customDir, { recursive: true });
    fs.writeFileSync(path.join(customDir, "SKILL.md"), "---\nname: exp-design\n---\n", "utf8");

    // Install must refuse to overwrite non-DEV-BUILD directory
    const blockedInstall = spawnSync(
      process.execPath,
      [INSTALL_SCRIPT, project, "--prefix", "exp-", "--skip-build"],
      { encoding: "utf8" },
    );
    expect(blockedInstall.status).toBe(1);
    expect(blockedInstall.stderr).toMatch(/DEV-BUILD/);

    // Uninstall must never delete non-DEV-BUILD directory
    const safeUninstall = spawnSync(
      process.execPath,
      [UNINSTALL_SCRIPT, project, "--prefix", "exp-"],
      { encoding: "utf8" },
    );
    expect(safeUninstall.status).toBe(0);
    expect(safeUninstall.stderr).toMatch(/Skipped non-DEV-BUILD/);
    expect(fs.existsSync(customDir)).toBe(true);
  });

  it("supports --target opencode and rejects unknown --target values", () => {
    const project = makeTempProject();

    const install = spawnSync(
      process.execPath,
      [INSTALL_SCRIPT, project, "--target", "opencode", "--skip-build"],
      { encoding: "utf8" },
    );
    expect(install.status).toBe(0);
    for (const suffix of SKILL_SUFFIXES) {
      expect(
        fs.existsSync(path.join(project, ".opencode", "skills", `cw-dev-${suffix}`, "SKILL.md")),
      ).toBe(true);
    }

    const uninstall = spawnSync(
      process.execPath,
      [UNINSTALL_SCRIPT, project, "--target", "opencode"],
      { encoding: "utf8" },
    );
    expect(uninstall.status).toBe(0);
    for (const suffix of SKILL_SUFFIXES) {
      expect(fs.existsSync(path.join(project, ".opencode", "skills", `cw-dev-${suffix}`))).toBe(
        false,
      );
    }

    const invalid = spawnSync(
      process.execPath,
      [INSTALL_SCRIPT, project, "--target", "unknown", "--skip-build"],
      { encoding: "utf8" },
    );
    expect(invalid.status).toBe(1);
    expect(invalid.stderr).toMatch(/Invalid --target/);
  });
});
