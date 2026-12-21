#!/usr/bin/env node
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { parseArgs } from "node:util";

export type LearningPhase = "design" | "build" | "walkthrough";

export interface ReadLearningOptions {
  phase: LearningPhase;
  learningsDir?: string;
}

export interface ReadLearningResult {
  phase: LearningPhase;
  path: string;
  exists: boolean;
  sha256: string | null;
  content: string;
}

export interface ApplyLearningOptions {
  phase: LearningPhase;
  beforeSha256: string;
  content: string;
  learningsDir?: string;
}

export interface ApplyLearningResult {
  phase: LearningPhase;
  path: string;
  sha256: string;
}

const VALID_PHASES = new Set<string>(["design", "build", "walkthrough"]);
const SHA256_RE = /^[0-9a-fA-F]{64}$/;

export function readLearning(options: ReadLearningOptions): ReadLearningResult {
  // Defensive validation separated from core read logic
  const phase = validatePhase(options.phase);
  const { resolvedDir, targetPath } = resolveSafeTarget(phase, options.learningsDir);

  if (!fs.existsSync(targetPath)) {
    return { phase, path: targetPath, exists: false, sha256: null, content: "" };
  }

  assertTargetInsideDir(targetPath, resolvedDir);
  const rawBytes = fs.readFileSync(targetPath);
  const content = decodeUtf8Strict(rawBytes, targetPath);
  return {
    phase,
    path: targetPath,
    exists: true,
    sha256: sha256Hex(rawBytes),
    content,
  };
}

export function applyLearning(options: ApplyLearningOptions): ApplyLearningResult {
  // Defensive validation separated from core atomic write
  const phase = validatePhase(options.phase);
  const expectedBefore = validateBeforeSha256(options.beforeSha256);
  const { resolvedDir, targetPath } = resolveSafeTarget(phase, options.learningsDir);
  const contentBytes = Buffer.from(options.content, "utf8");
  decodeUtf8Strict(contentBytes, "stdin content");

  const exists = fs.existsSync(targetPath);
  if (exists) {
    assertTargetInsideDir(targetPath, resolvedDir);
    const currentBytes = fs.readFileSync(targetPath);
    const actualSha = sha256Hex(currentBytes);
    if (expectedBefore === "none") {
      throw new Error(
        `Learning file "${targetPath}" already exists (sha256: ${actualSha.slice(0, 12)}...). Pass its current --before-sha256 instead of "none".`,
      );
    }
    if (actualSha !== expectedBefore) {
      throw new Error(
        `Concurrent modification detected for "${targetPath}": disk sha256 (${actualSha.slice(0, 12)}...) does not match --before-sha256 (${expectedBefore.slice(0, 12)}...).\n  - Re-run \`learning_store.mjs read --phase ${phase}\`, reconcile the diff, and get fresh user approval before applying.`,
      );
    }
  } else if (expectedBefore !== "none") {
    throw new Error(
      `Learning file "${targetPath}" does not exist yet. Pass --before-sha256 none for initial creation.`,
    );
  }

  // Core atomic write: ensure directory exists (0o700) and rename temp file into place
  fs.mkdirSync(resolvedDir, { recursive: true, mode: 0o700 });
  const realDir = fs.realpathSync(resolvedDir);
  assertOutsideSkillInstallation(realDir);
  const finalPath = path.join(realDir, `${phase}.md`);
  writeAtomically(finalPath, contentBytes);

  return {
    phase,
    path: finalPath,
    sha256: sha256Hex(contentBytes),
  };
}

function validatePhase(phase: string | undefined): LearningPhase {
  if (!phase || !VALID_PHASES.has(phase)) {
    throw new Error(
      `Invalid --phase "${phase ?? ""}". Expected one of: design, build, walkthrough.`,
    );
  }
  return phase as LearningPhase;
}

function validateBeforeSha256(value: string | undefined): string {
  if (!value) {
    throw new Error('Missing --before-sha256. Pass "none" or a 64-character SHA-256 hex digest.');
  }
  if (value === "none") return "none";
  if (SHA256_RE.test(value)) return value.toLowerCase();
  throw new Error(
    `Invalid --before-sha256 "${value}". Expected "none" or a 64-character SHA-256 hex digest.`,
  );
}

function resolveSafeTarget(
  phase: LearningPhase,
  explicitDir?: string,
): { resolvedDir: string; targetPath: string } {
  const envDir = process.env.CW_LEARNINGS_DIR?.trim();
  const rawDir =
    explicitDir && explicitDir.trim().length > 0
      ? explicitDir
      : envDir && envDir.length > 0
        ? envDir
        : path.join(os.homedir(), ".config", "cw", "learnings");

  const resolvedDir = resolveThroughExistingAncestor(path.resolve(rawDir));
  assertOutsideSkillInstallation(resolvedDir);
  return {
    resolvedDir,
    targetPath: path.join(resolvedDir, `${phase}.md`),
  };
}

function resolveThroughExistingAncestor(target: string): string {
  const tail: string[] = [];
  let cursor = target;
  while (!fs.existsSync(cursor)) {
    const parent = path.dirname(cursor);
    if (parent === cursor) break;
    tail.unshift(path.basename(cursor));
    cursor = parent;
  }
  const base = fs.existsSync(cursor) ? fs.realpathSync(cursor) : cursor;
  return path.join(base, ...tail);
}

function assertOutsideSkillInstallation(resolvedDir: string): void {
  const scriptDir = path.dirname(fileURLToPath(import.meta.url));
  const candidates: string[] = [];
  if (path.basename(scriptDir) === "scripts") {
    candidates.push(path.dirname(scriptDir));
  } else {
    candidates.push(path.resolve(scriptDir, "../../skills/cw-learn"));
  }

  for (const candidate of candidates) {
    if (!fs.existsSync(candidate)) continue;
    const skillRoot = fs.realpathSync(candidate);
    if (resolvedDir === skillRoot || resolvedDir.startsWith(`${skillRoot}${path.sep}`)) {
      throw new Error(
        `Learnings directory "${resolvedDir}" must be outside the cw-learn skill installation directory ("${skillRoot}").`,
      );
    }
  }
}

function assertTargetInsideDir(targetPath: string, resolvedDir: string): void {
  const realDir = fs.realpathSync(resolvedDir);
  const realTarget = fs.realpathSync(targetPath);
  if (realTarget !== path.join(realDir, path.basename(targetPath))) {
    throw new Error(
      `Target "${targetPath}" escapes learnings directory via symlink (${realTarget}).`,
    );
  }
}

function decodeUtf8Strict(bytes: Buffer, label: string): string {
  try {
    return new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  } catch {
    throw new Error(`${label} must be valid UTF-8 Markdown.`);
  }
}

function sha256Hex(bytes: Buffer): string {
  return crypto.createHash("sha256").update(bytes).digest("hex");
}

function writeAtomically(targetPath: string, bytes: Buffer): void {
  const dir = path.dirname(targetPath);
  const tmpPath = path.join(dir, `.cw-learn-${process.pid}-${Date.now()}.tmp`);
  try {
    fs.writeFileSync(tmpPath, bytes, { mode: 0o600 });
    fs.renameSync(tmpPath, targetPath);
  } catch (error) {
    if (fs.existsSync(tmpPath)) fs.rmSync(tmpPath, { force: true });
    throw error;
  }
}

function main(argv: string[]): number {
  try {
    const subcommand = argv[0];
    if (subcommand !== "read" && subcommand !== "apply") {
      throw new Error(
        "Usage: node learning_store.mjs read --phase <design|build|walkthrough> | apply --phase <design|build|walkthrough> --before-sha256 <sha256|none>",
      );
    }

    const parsed = parseArgs({
      args: argv.slice(1),
      allowPositionals: false,
      options: {
        phase: { type: "string" },
        "before-sha256": { type: "string" },
      },
    });

    if (subcommand === "read") {
      const result = readLearning({ phase: parsed.values.phase as LearningPhase });
      process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
      return 0;
    }

    const content = fs.readFileSync(0, "utf8");
    const result = applyLearning({
      phase: parsed.values.phase as LearningPhase,
      beforeSha256: parsed.values["before-sha256"] ?? "",
      content,
    });
    process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
    return 0;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`[cw-learn:store] FAILED:\n  - ${message}\n`);
    return 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  process.exitCode = main(process.argv.slice(2));
}
