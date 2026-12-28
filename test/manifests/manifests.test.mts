import { spawnSync } from "node:child_process";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { describe, expect, it } from "vitest";

const require = createRequire(import.meta.url);
const dshPlugin = require("../../lib/index.js") as {
  name: string;
  SKILLS: string[];
};

const REPO_ROOT = path.resolve(".");
const EXPECTED_SKILLS = [
  "cw-discover",
  "cw-slices",
  "cw-design",
  "cw-build",
  "cw-walkthrough",
  "cw-prefs",
  "dumb-it-down",
];

function readJson<T = Record<string, unknown>>(relPath: string): T {
  return JSON.parse(fs.readFileSync(path.join(REPO_ROOT, relPath), "utf8")) as T;
}

describe("Multi-agent plugin manifests & release version sync", () => {
  const pkg = readJson<{
    name: string;
    version: string;
    description: string;
    license: string;
    files: string[];
  }>("package.json");

  const claudePlugin = readJson<{
    name: string;
    version: string;
    description: string;
    license: string;
    author: { name: string };
  }>(".claude-plugin/plugin.json");

  const claudeMarketplace = readJson<{
    name: string;
    description: string;
    owner: { name: string };
    plugins: Array<{ name: string; source: string; version: string; description: string }>;
  }>(".claude-plugin/marketplace.json");

  const codexPlugin = readJson<{
    name: string;
    version: string;
    description: string;
    license: string;
    skills: string;
    author: { name: string };
    interface: { displayName: string; shortDescription: string };
  }>(".codex-plugin/plugin.json");

  const codexMarketplace = readJson<{
    name: string;
    interface: { displayName: string };
    plugins: Array<{
      name: string;
      source: { source: string; path: string };
      policy: { installation: string; authentication: string };
    }>;
  }>(".agents/plugins/marketplace.json");

  it("keeps all plugin & marketplace versions, descriptions, and licenses synced with package.json", () => {
    expect(claudePlugin.version).toBe(pkg.version);
    expect(claudePlugin.description).toBe(pkg.description);
    expect(claudePlugin.license).toBe(pkg.license);

    expect(claudeMarketplace.description).toBe(pkg.description);
    expect(claudeMarketplace.plugins[0].version).toBe(pkg.version);
    expect(claudeMarketplace.plugins[0].description).toBe(pkg.description);

    expect(codexPlugin.version).toBe(pkg.version);
    expect(codexPlugin.description).toBe(pkg.description);
    expect(codexPlugin.license).toBe(pkg.license);
  });

  it("maintains consistent plugin and marketplace identifiers across Claude Code and Codex CLI", () => {
    expect(claudePlugin.name).toBe("cw");
    expect(codexPlugin.name).toBe("cw");
    expect(claudeMarketplace.name).toBe("comprehension-workflow");
    expect(codexMarketplace.name).toBe("comprehension-workflow");

    expect(claudeMarketplace.plugins[0].name).toBe("cw");
    expect(claudeMarketplace.plugins[0].source).toBe("./");

    expect(codexMarketplace.plugins[0].name).toBe("cw");
    expect(codexMarketplace.plugins[0].source).toEqual({ source: "local", path: "./" });
    expect(codexMarketplace.plugins[0].policy.installation).toBe("AVAILABLE");
  });

  it("points to a valid skills/ directory containing all 7 skills matching DSH plugin SKILLS", () => {
    const codexSkillsDir = path.resolve(REPO_ROOT, codexPlugin.skills);
    expect(codexSkillsDir).toBe(path.join(REPO_ROOT, "skills"));

    for (const skill of EXPECTED_SKILLS) {
      expect(fs.existsSync(path.join(codexSkillsDir, skill, "SKILL.md"))).toBe(true);
    }
    expect(dshPlugin.SKILLS).toEqual(EXPECTED_SKILLS);
  });

  it("keeps DSH npm package files clean of Claude/Codex manifest directories", () => {
    expect(pkg.files).not.toContain(".claude-plugin");
    expect(pkg.files).not.toContain(".codex-plugin");
    expect(pkg.files).not.toContain(".agents");
  });

  it("passes scripts/sync-manifests.mjs --check with zero drift", () => {
    const result = spawnSync(
      process.execPath,
      [path.join(REPO_ROOT, "scripts/sync-manifests.mjs"), "--check"],
      { encoding: "utf8" },
    );
    expect(result.status).toBe(0);
    expect(result.stdout).toContain(`v${pkg.version}`);
  });
});
