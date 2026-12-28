import fs from "node:fs";
import { createRequire } from "node:module";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";

const require = createRequire(import.meta.url);
const plugin = require("../../lib/index.js") as {
  name: string;
  SKILLS: string[];
  apply: (
    ctx: { effect?: (fn: () => () => void) => void },
    config?: { skillsDir?: string },
  ) => void;
};

const tempDirs: string[] = [];

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("DSH plugin wrapper (lib/index.js)", () => {
  it("exports all 7 standalone skills with zero Ruby dependency checks", () => {
    expect(plugin.name).toBe("comprehension-workflow");
    expect(plugin.SKILLS).toEqual([
      "cw-discover",
      "cw-slices",
      "cw-design",
      "cw-build",
      "cw-walkthrough",
      "cw-prefs",
      "dumb-it-down",
    ]);

    const source = fs.readFileSync(path.resolve("lib/index.js"), "utf8");
    expect(source).not.toMatch(/ruby/i);
  });

  it("mounts all 7 skills into skillsDir and cleans them up on dispose", () => {
    const skillsDir = fs.mkdtempSync(path.join(os.tmpdir(), "cw-dsh-test-"));
    tempDirs.push(skillsDir);

    let dispose: (() => void) | undefined;
    plugin.apply(
      {
        effect(fn) {
          dispose = fn();
        },
      },
      { skillsDir },
    );

    for (const skill of plugin.SKILLS) {
      const target = path.join(skillsDir, skill);
      expect(fs.existsSync(path.join(target, "SKILL.md"))).toBe(true);
    }

    dispose?.();
    for (const skill of plugin.SKILLS) {
      expect(fs.existsSync(path.join(skillsDir, skill))).toBe(false);
    }
  });
});
