import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";

const REPO_SKILLS_DIR = path.resolve("skills");
const CLI_SCRIPTS = [
  "cw-design/scripts/validate_draft.mjs",
  "cw-design/scripts/resolve_config.mjs",
  "cw-design/scripts/validate_design_trace.mjs",
  "cw-design/scripts/approve_design.mjs",
  "cw-build/scripts/start_build.mjs",
  "cw-build/scripts/check_blast_radius.mjs",
  "cw-build/scripts/validate_build_trace.mjs",
  "cw-build/scripts/verify_build_design.mjs",
  "cw-build/scripts/finish_build.mjs",
  "cw-prefs/scripts/prefs_store.mjs",
  "cw-walkthrough/scripts/load_context.mjs",
];

const tempDirs: string[] = [];

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("CLI .mjs scripts invoked via symlinked skills directory", () => {
  it("executes main() instead of exiting silently when called through a directory symlink", () => {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), "cw-symlink-cli-"));
    tempDirs.push(root);

    const linkedSkillsDir = path.join(root, "linked-skills");
    fs.symlinkSync(
      REPO_SKILLS_DIR,
      linkedSkillsDir,
      process.platform === "win32" ? "junction" : "dir",
    );

    for (const relScript of CLI_SCRIPTS) {
      const symlinkedScript = path.join(linkedSkillsDir, relScript);
      const args = relScript.endsWith("load_context.mjs")
        ? [symlinkedScript, root]
        : [symlinkedScript];

      const proc = spawnSync(process.execPath, args, { encoding: "utf8" });
      const combinedOutput = `${proc.stdout}${proc.stderr}`.trim();

      expect(proc.status, `${relScript} exited silently via symlink`).toBe(1);
      expect(
        combinedOutput.length,
        `${relScript} produced empty output via symlink`,
      ).toBeGreaterThan(0);
    }
  });
});
