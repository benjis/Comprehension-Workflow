#!/usr/bin/env node
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { validateDesignTrace } from "./validate_design_trace.mjs";
import { extractTitle, validateDraft } from "./validator.mjs";

export interface ApproveOptions {
  draftPath: string;
  response?: string;
  supersede?: boolean;
}

export interface DesignLock {
  path: string;
  sha256: string;
  trace_sha256?: string;
  revision: number;
  approved_at: string;
  human_response: string;
}

export interface SliceState {
  slice_id: string;
  title: string;
  status: string;
  design: DesignLock;
  [key: string]: unknown;
}

interface StateFile {
  schema_version: 1;
  active_slice: string;
  slices: Record<string, SliceState>;
}

interface ResolvedDraft {
  projectRoot: string;
  sliceId: string;
  relativePath: string;
  realPath: string;
}

const SLICE_ID_RE = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

export function approveDesign(options: ApproveOptions): SliceState {
  // Defensive validation separated from core approval & state locking
  const resolved = resolveCanonicalDraftPath(options.draftPath);
  const { rawBytes, title } = readAndValidateDraft(resolved.realPath, resolved.relativePath);
  const { traceSha256 } = readAndValidateDesignTrace(resolved.realPath, resolved.sliceId);
  const statePath = path.join(resolved.projectRoot, ".cw", "state.json");
  const state = loadAndValidateState(statePath);

  // Core business logic: hash on-disk bytes, enforce lock rules, atomically persist state
  const digest = crypto.createHash("sha256").update(rawBytes).digest("hex");
  const existing = state.slices[resolved.sliceId];
  const response = options.response?.trim() || "Approved";
  const supersede = Boolean(options.supersede);

  if (existing?.design) {
    if (existing.design.sha256 === digest) {
      if (supersede) {
        throw new Error(
          `Draft "${resolved.relativePath}" is unchanged (sha256 matches revision ${existing.design.revision}).\n  - Edit the draft before using --supersede, or omit --supersede to keep revision ${existing.design.revision}.`,
        );
      }
      return existing;
    }

    if (!supersede) {
      const nextRev = existing.design.revision + 1;
      throw new Error(
        `Slice "${resolved.sliceId}" is already approved (revision ${existing.design.revision}, sha256: ${existing.design.sha256.slice(0, 12)}...).\n  - If the user explicitly approved a revised design, re-run with --supersede to bump design.revision to ${nextRev}.`,
      );
    }
  }

  const revision = existing?.design ? existing.design.revision + 1 : 1;
  const updatedSlice: SliceState = {
    ...(existing ?? {}),
    slice_id: resolved.sliceId,
    title,
    status: "design_approved",
    design: {
      path: resolved.relativePath,
      sha256: digest,
      trace_sha256: traceSha256,
      revision,
      approved_at: new Date().toISOString(),
      human_response: response,
    },
  };

  state.active_slice = resolved.sliceId;
  state.slices[resolved.sliceId] = updatedSlice;
  writeJsonAtomically(statePath, state);
  return updatedSlice;
}

function resolveCanonicalDraftPath(inputPath: string): ResolvedDraft {
  if (!inputPath || inputPath.trim().length === 0) {
    throw new Error("Missing <draft_path>. Expected <project>/.cw/slices/<slice-id>/design.md.");
  }

  const absolute = path.resolve(inputPath);
  let realPath: string;
  try {
    realPath = fs.realpathSync(absolute);
  } catch {
    throw new Error(`Draft file not found: ${inputPath}`);
  }

  const normalized = realPath.split(path.sep).join("/");
  const match = /^(.*)\/\.cw\/slices\/([^/]+)\/design\.md$/.exec(normalized);
  if (!match || !match[1]) {
    throw new Error(
      `Draft path must resolve to <project>/.cw/slices/<slice-id>/design.md (got "${realPath}").`,
    );
  }

  const projectRoot = match[1].split("/").join(path.sep);
  const sliceId = match[2];
  if (!SLICE_ID_RE.test(sliceId)) {
    throw new Error(
      `Invalid slice_id "${sliceId}". Use lowercase kebab-case matching /^[a-z0-9]+(?:-[a-z0-9]+)*$/.`,
    );
  }

  return {
    projectRoot,
    sliceId,
    relativePath: `.cw/slices/${sliceId}/design.md`,
    realPath,
  };
}

function readAndValidateDraft(
  realPath: string,
  relativePath: string,
): { rawBytes: Buffer; content: string; title: string } {
  const rawBytes = fs.readFileSync(realPath);
  let content: string;
  try {
    content = new TextDecoder("utf-8", { fatal: true }).decode(rawBytes);
  } catch {
    throw new Error(`Draft "${relativePath}" is not valid UTF-8.`);
  }

  const validation = validateDraft(content, relativePath);
  if (!validation.ok) {
    const first = validation.issues[0];
    throw new Error(
      `Draft validation failed (${validation.issues.length} issue(s)) — e.g., Line ${first.line}: ${first.message}\n  - Approval NOT recorded. Fix ${relativePath} and re-run approve_design.mjs.`,
    );
  }

  const title = extractTitle(content);
  if (!title) {
    throw new Error(`Draft "${relativePath}" is missing an H1 title.`);
  }

  return { rawBytes, content, title };
}

function readAndValidateDesignTrace(
  draftRealPath: string,
  sliceId: string,
): { traceSha256: string } {
  const tracePath = path.join(path.dirname(draftRealPath), "trace.json");
  const relativeTracePath = `.cw/slices/${sliceId}/trace.json`;

  if (!fs.existsSync(tracePath)) {
    throw new Error(
      `Missing trace graph "${relativeTracePath}". Initialize trace.json before running approve_design.mjs.`,
    );
  }

  let parsed: unknown;
  let traceSha256: string;
  try {
    const rawBytes = fs.readFileSync(tracePath);
    traceSha256 = crypto.createHash("sha256").update(rawBytes).digest("hex");
    const text = new TextDecoder("utf-8", { fatal: true }).decode(rawBytes);
    parsed = JSON.parse(text);
  } catch (error) {
    const detail = error instanceof Error ? error.message : String(error);
    throw new Error(
      `Trace graph "${relativeTracePath}" is not valid UTF-8 JSON (${detail}). Approval NOT recorded.`,
    );
  }

  const validation = validateDesignTrace(parsed);
  if (!validation.ok) {
    const first = validation.errors[0];
    throw new Error(
      `Trace validation failed (${validation.errors.length} issue(s)) in ${relativeTracePath} — e.g., ${first}\n  - Approval NOT recorded. Fix ${relativeTracePath} and re-run approve_design.mjs.`,
    );
  }

  const actualSlice = (parsed as { slice: string }).slice;
  if (actualSlice !== sliceId) {
    throw new Error(
      `Trace graph "${relativeTracePath}" has slice "${actualSlice}", expected "${sliceId}". Approval NOT recorded.`,
    );
  }

  return { traceSha256 };
}

function loadAndValidateState(statePath: string): StateFile {
  if (!fs.existsSync(statePath)) {
    return { schema_version: 1, active_slice: "", slices: {} };
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(fs.readFileSync(statePath, "utf8"));
  } catch (error) {
    const detail = error instanceof Error ? error.message : String(error);
    throw new Error(
      `Existing .cw/state.json is malformed JSON (${detail}). Refusing to overwrite.`,
    );
  }

  if (
    typeof parsed !== "object" ||
    parsed === null ||
    (parsed as { schema_version?: unknown }).schema_version !== 1 ||
    typeof (parsed as { slices?: unknown }).slices !== "object" ||
    (parsed as { slices?: unknown }).slices === null
  ) {
    throw new Error(
      "Existing .cw/state.json has an unsupported schema_version or invalid structure. Refusing to overwrite.",
    );
  }

  return parsed as StateFile;
}

function writeJsonAtomically(targetPath: string, data: StateFile): void {
  const dir = path.dirname(targetPath);
  fs.mkdirSync(dir, { recursive: true });
  const tmpPath = path.join(dir, `.state-${process.pid}-${Date.now()}.tmp`);
  try {
    fs.writeFileSync(tmpPath, `${JSON.stringify(data, null, 2)}\n`, "utf8");
    fs.renameSync(tmpPath, targetPath);
  } catch (error) {
    if (fs.existsSync(tmpPath)) fs.rmSync(tmpPath, { force: true });
    throw error;
  }
}

function main(argv: string[]): number {
  try {
    const parsed = parseArgs({
      args: argv,
      allowPositionals: true,
      options: {
        supersede: { type: "boolean", default: false },
        response: { type: "string" },
      },
    });

    if (parsed.positionals.length !== 1) {
      throw new Error(
        "Usage: node approve_design.mjs <draft_path> [--supersede] [--response <text>]",
      );
    }

    const result = approveDesign({
      draftPath: parsed.positionals[0],
      supersede: parsed.values.supersede,
      response: parsed.values.response,
    });
    process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
    return 0;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`[cw-design:approve] FAILED:\n  - ${message}\n`);
    return 1;
  }
}

function isMainModule(): boolean {
  if (!process.argv[1]) return false;
  const selfPath = fileURLToPath(import.meta.url);
  try {
    return fs.realpathSync(path.resolve(process.argv[1])) === fs.realpathSync(selfPath);
  } catch {
    return path.resolve(process.argv[1]) === path.resolve(selfPath);
  }
}

if (isMainModule()) {
  process.exitCode = main(process.argv.slice(2));
}
