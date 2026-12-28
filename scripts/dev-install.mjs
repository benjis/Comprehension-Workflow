#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

const SKILLS = [
  { source: "cw-discover", suffix: "discover" },
  { source: "cw-slices", suffix: "slices" },
  { source: "cw-design", suffix: "design" },
  { source: "cw-build", suffix: "build" },
  { source: "cw-walkthrough", suffix: "walkthrough" },
  { source: "cw-prefs", suffix: "prefs" },
  { source: "dumb-it-down", suffix: "dumb-it-down" },
];
const DEFAULT_PREFIX = "cw-dev-";
const DEFAULT_TARGET = "agents";
const TARGET_DIRS = {
  agents: ".agents",
  opencode: ".opencode",
  claude: ".claude",
};
const PREFIX_RE = /^[a-z][a-z0-9-]*$/;
const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

function readGitMetadata(repoRoot) {
  let commit = "unknown";
  let dirty = false;
  try {
    commit = execFileSync("git", ["-C", repoRoot, "rev-parse", "--short", "HEAD"], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    }).trim();
    const status = execFileSync("git", ["-C", repoRoot, "status", "--porcelain"], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    }).trim();
    dirty = status.length > 0;
  } catch {
    // Allow installing even from a non-git archive checkout.
  }
  return { commit, dirty };
}

function validateTarget(target) {
  if (!(target in TARGET_DIRS)) {
    throw new Error(
      `Invalid --target "${target}". Supported targets: ${Object.keys(TARGET_DIRS).join(", ")}.`,
    );
  }
  return target;
}

function validateTargetProject(rawTarget) {
  if (!rawTarget || rawTarget.trim().length === 0) {
    throw new Error(
      "Usage: node scripts/dev-install.mjs <target_project_dir> [--prefix <prefix>] [--target agents|opencode|claude] [--skip-build]",
    );
  }
  const resolved = fs.realpathSync(path.resolve(rawTarget));
  if (!fs.statSync(resolved).isDirectory()) {
    throw new Error(`Target project is not a directory: ${resolved}`);
  }
  const home = fs.realpathSync(os.homedir());
  const globalAgents = path.join(home, ".agents");
  if (
    resolved === home ||
    resolved === globalAgents ||
    resolved.startsWith(`${globalAgents}${path.sep}`)
  ) {
    throw new Error("Choose a project directory outside $HOME and ~/.agents.");
  }
  return resolved;
}

function validatePrefix(prefix) {
  if (!PREFIX_RE.test(prefix)) {
    throw new Error(
      `Invalid --prefix "${prefix}". Use lowercase letters, digits, and hyphens starting with a letter (e.g. "cw-dev-").`,
    );
  }
  return prefix;
}

function rewriteSkillFrontmatter(skillMdPath, targetName) {
  const original = fs.readFileSync(skillMdPath, "utf8");
  const updated = original.replace(/^(---\r?\n[\s\S]*?^name:\s*)([^\r\n]+)$/m, `$1${targetName}`);
  if (updated === original && !new RegExp(`^name:\\s*${targetName}$`, "m").test(original)) {
    throw new Error(`Could not update frontmatter name in ${skillMdPath}`);
  }
  fs.writeFileSync(skillMdPath, updated, "utf8");
}

function installOneSkill({ sourceDir, targetDir, targetName, metadata }) {
  if (!fs.existsSync(sourceDir)) {
    throw new Error(`Missing source skill directory: ${sourceDir}`);
  }

  if (fs.existsSync(targetDir)) {
    const stat = fs.lstatSync(targetDir);
    if (!stat.isDirectory() || !fs.existsSync(path.join(targetDir, "DEV-BUILD"))) {
      throw new Error(
        `Refusing to overwrite existing non-DEV-BUILD path: ${targetDir}. Choose another --prefix or remove it manually.`,
      );
    }
    fs.rmSync(targetDir, { recursive: true, force: true });
  }

  fs.mkdirSync(path.dirname(targetDir), { recursive: true });
  fs.cpSync(sourceDir, targetDir, { recursive: true });
  rewriteSkillFrontmatter(path.join(targetDir, "SKILL.md"), targetName);

  const devBuild = {
    version: metadata.version,
    source_commit: metadata.commit,
    working_tree_dirty: metadata.dirty,
    skill: targetName,
    installed_at: metadata.installedAt,
  };
  fs.writeFileSync(
    path.join(targetDir, "DEV-BUILD"),
    `${JSON.stringify(devBuild, null, 2)}\n`,
    "utf8",
  );
}

function main(argv) {
  try {
    const parsed = parseArgs({
      args: argv,
      allowPositionals: true,
      options: {
        prefix: { type: "string", default: DEFAULT_PREFIX },
        target: { type: "string", default: DEFAULT_TARGET },
        "skip-build": { type: "boolean", default: false },
      },
    });

    if (parsed.positionals.length !== 1) {
      throw new Error(
        "Usage: node scripts/dev-install.mjs <target_project_dir> [--prefix <prefix>] [--target agents|opencode|claude] [--skip-build]",
      );
    }

    const targetProject = validateTargetProject(parsed.positionals[0]);
    const prefix = validatePrefix(parsed.values.prefix);
    const target = validateTarget(parsed.values.target);

    if (!parsed.values["skip-build"]) {
      execFileSync("npm", ["run", "build"], { cwd: REPO_ROOT, stdio: "inherit" });
    }

    const pkg = JSON.parse(fs.readFileSync(path.join(REPO_ROOT, "package.json"), "utf8"));
    const git = readGitMetadata(REPO_ROOT);
    const metadata = {
      version: pkg.version,
      commit: git.commit,
      dirty: git.dirty,
      installedAt: new Date().toISOString(),
    };

    const skillsDest = path.join(targetProject, TARGET_DIRS[target], "skills");
    const installed = [];
    for (const skill of SKILLS) {
      const targetName = `${prefix}${skill.suffix}`;
      const sourceDir = path.join(REPO_ROOT, "skills", skill.source);
      const targetDir = path.join(skillsDest, targetName);
      installOneSkill({ sourceDir, targetDir, targetName, metadata });
      installed.push(targetName);
    }

    process.stdout.write(
      `Installed ${installed.join(", ")} into ${skillsDest}\n` +
        `Version ${metadata.version} (${metadata.commit}, ${metadata.dirty ? "dirty" : "clean"})\n`,
    );
    return 0;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`[cw:dev-install] FAILED: ${message}\n`);
    return 1;
  }
}

process.exitCode = main(process.argv.slice(2));
