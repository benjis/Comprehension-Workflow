#!/usr/bin/env node
import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";

function runGitLines(args) {
  try {
    const out = execFileSync("git", args, {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    });
    return out
      .split(/\r?\n/)
      .map((line) => line.trim())
      .filter((line) => line.length > 0);
  } catch {
    return [];
  }
}

function collectDiffSrcFiles(baseRef) {
  const candidates = new Set([
    ...runGitLines(["diff", "--name-only", `${baseRef}..HEAD`]),
    ...runGitLines(["diff", "--name-only"]),
    ...runGitLines(["diff", "--cached", "--name-only"]),
  ]);

  return Array.from(candidates)
    .filter((filePath) => /^src\/.+\.mts$/.test(filePath) && fs.existsSync(path.resolve(filePath)))
    .sort();
}

function main(argv) {
  const parsed = parseArgs({
    args: argv,
    allowPositionals: false,
    options: {
      base: { type: "string", default: "HEAD~1" },
      files: { type: "string" },
    },
  });

  let targetFiles;
  if (typeof parsed.values.files === "string" && parsed.values.files.trim().length > 0) {
    targetFiles = parsed.values.files
      .split(",")
      .map((item) => item.trim())
      .filter((item) => item.length > 0 && fs.existsSync(path.resolve(item)));
  } else {
    targetFiles = collectDiffSrcFiles(parsed.values.base);
  }

  if (targetFiles.length === 0) {
    process.stdout.write("[cw:mutation:diff] No src/**/*.mts changes in diff; skipping (0s).\n");
    return 0;
  }

  process.stdout.write(
    `[cw:mutation:diff] Running incremental StrykerJS on ${targetFiles.length} file(s): ${targetFiles.join(", ")}\n`,
  );

  const strykerBin = path.resolve("node_modules/.bin/stryker");
  const proc = spawnSync(strykerBin, ["run", "-m", targetFiles.join(","), "--incremental"], {
    stdio: "inherit",
    shell: process.platform === "win32",
  });

  if (proc.error) {
    process.stderr.write(`[cw:mutation:diff] Failed to run stryker: ${proc.error.message}\n`);
    return 1;
  }
  return typeof proc.status === "number" ? proc.status : 1;
}

process.exitCode = main(process.argv.slice(2));
