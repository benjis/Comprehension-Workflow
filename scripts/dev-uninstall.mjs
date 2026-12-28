#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";

const SKILL_SUFFIXES = [
  "discover",
  "slices",
  "design",
  "build",
  "walkthrough",
  "prefs",
  "dumb-it-down",
];
const DEFAULT_PREFIX = "cw-dev-";
const DEFAULT_TARGET = "agents";
const TARGET_DIRS = {
  agents: ".agents",
  opencode: ".opencode",
  claude: ".claude",
};
const PREFIX_RE = /^[a-z][a-z0-9-]*$/;

function main(argv) {
  try {
    const parsed = parseArgs({
      args: argv,
      allowPositionals: true,
      options: {
        prefix: { type: "string", default: DEFAULT_PREFIX },
        target: { type: "string", default: DEFAULT_TARGET },
      },
    });

    if (parsed.positionals.length !== 1) {
      throw new Error(
        "Usage: node scripts/dev-uninstall.mjs <target_project_dir> [--prefix <prefix>] [--target agents|opencode|claude]",
      );
    }

    const prefix = parsed.values.prefix;
    if (!PREFIX_RE.test(prefix)) {
      throw new Error(`Invalid --prefix "${prefix}".`);
    }

    const target = parsed.values.target;
    if (!(target in TARGET_DIRS)) {
      throw new Error(
        `Invalid --target "${target}". Supported targets: ${Object.keys(TARGET_DIRS).join(", ")}.`,
      );
    }

    const targetProject = fs.realpathSync(path.resolve(parsed.positionals[0]));
    if (!fs.statSync(targetProject).isDirectory()) {
      throw new Error(`Target project is not a directory: ${targetProject}`);
    }

    const skillsDest = path.join(targetProject, TARGET_DIRS[target], "skills");
    const removed = [];
    const skipped = [];

    for (const suffix of SKILL_SUFFIXES) {
      const targetName = `${prefix}${suffix}`;
      const targetDir = path.join(skillsDest, targetName);
      if (!fs.existsSync(targetDir)) continue;

      const stat = fs.lstatSync(targetDir);
      const marker = path.join(targetDir, "DEV-BUILD");
      if (!stat.isDirectory() || stat.isSymbolicLink() || !fs.existsSync(marker)) {
        skipped.push(targetName);
        continue;
      }

      fs.rmSync(targetDir, { recursive: true, force: true });
      removed.push(targetName);
    }

    if (removed.length > 0) {
      process.stdout.write(`Removed ${removed.join(", ")} from ${skillsDest}\n`);
    } else {
      process.stdout.write(`No DEV-BUILD skills with prefix "${prefix}" found in ${skillsDest}\n`);
    }
    if (skipped.length > 0) {
      process.stderr.write(
        `[cw:dev-uninstall] Skipped non-DEV-BUILD directories: ${skipped.join(", ")}\n`,
      );
    }
    return 0;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`[cw:dev-uninstall] FAILED: ${message}\n`);
    return 1;
  }
}

process.exitCode = main(process.argv.slice(2));
