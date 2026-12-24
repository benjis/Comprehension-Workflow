#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

function readJson(filePath) {
  return JSON.parse(fs.readFileSync(filePath, "utf8"));
}

function formatJson(data) {
  return `${JSON.stringify(data, null, 2)}\n`;
}

function syncTarget(relPath, updater, checkOnly) {
  const fullPath = path.join(REPO_ROOT, relPath);
  const originalText = fs.readFileSync(fullPath, "utf8");
  const data = JSON.parse(originalText);
  updater(data);
  const nextText = formatJson(data);

  if (originalText === nextText) {
    return { relPath, changed: false };
  }

  if (!checkOnly) {
    fs.writeFileSync(fullPath, nextText, "utf8");
  }
  return { relPath, changed: true };
}

function main(argv) {
  try {
    const parsed = parseArgs({
      args: argv,
      allowPositionals: false,
      options: {
        check: { type: "boolean", default: false },
      },
    });

    const checkOnly = parsed.values.check;
    const pkg = readJson(path.join(REPO_ROOT, "package.json"));
    const { version, description, license } = pkg;

    if (typeof version !== "string" || version.trim() === "") {
      throw new Error("package.json is missing a valid version.");
    }

    const targets = [
      {
        relPath: ".claude-plugin/plugin.json",
        update(data) {
          data.version = version;
          data.description = description;
          data.license = license;
        },
      },
      {
        relPath: ".claude-plugin/marketplace.json",
        update(data) {
          data.description = description;
          if (!Array.isArray(data.plugins) || data.plugins.length === 0) {
            throw new Error(".claude-plugin/marketplace.json must define at least one plugin.");
          }
          data.plugins[0].version = version;
          data.plugins[0].description = description;
        },
      },
      {
        relPath: ".codex-plugin/plugin.json",
        update(data) {
          data.version = version;
          data.description = description;
          data.license = license;
        },
      },
    ];

    const results = targets.map((t) => syncTarget(t.relPath, t.update, checkOnly));
    const drifted = results.filter((r) => r.changed).map((r) => r.relPath);

    if (checkOnly) {
      if (drifted.length > 0) {
        process.stderr.write(
          `[cw:sync-manifests] Out of sync with package.json (v${version}): ${drifted.join(", ")}\n` +
            "Run `npm run sync:manifests` to update.\n",
        );
        return 1;
      }
      process.stdout.write(
        `[cw:sync-manifests] All plugin manifests match package.json (v${version}).\n`,
      );
      return 0;
    }

    if (drifted.length > 0) {
      process.stdout.write(
        `[cw:sync-manifests] Synced ${drifted.join(", ")} to v${version}.\n`,
      );
    } else {
      process.stdout.write(
        `[cw:sync-manifests] Already up to date with package.json (v${version}).\n`,
      );
    }
    return 0;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`[cw:sync-manifests] FAILED: ${message}\n`);
    return 1;
  }
}

process.exitCode = main(process.argv.slice(2));
