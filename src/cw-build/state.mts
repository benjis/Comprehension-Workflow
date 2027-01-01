import { execFileSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";

export interface DesignLock {
  path: string;
  sha256: string;
  trace_sha256?: string;
  revision: number;
  approved_at: string;
  human_response: string;
}

export interface BuildState {
  base_commit?: string;
  branch?: string;
  source_commit?: string;
  changed_files?: string[];
  build_design_path?: string;
  test_commands?: string[];
  coverage?: { tested: number; gaps: number };
  verified_at?: string;
  completed_at?: string;
  [key: string]: unknown;
}

export interface SliceState {
  slice_id: string;
  title: string;
  status: string;
  design: DesignLock;
  build?: BuildState;
  [key: string]: unknown;
}

export interface StateFile {
  schema_version: 1;
  active_slice: string;
  slices: Record<string, SliceState>;
}

export interface ResolvedSliceFile {
  projectRoot: string;
  sliceId: string;
  relativePath: string;
  realPath: string;
  statePath: string;
  designPath: string;
}

const SLICE_ID_RE = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const GIT_OPERATION_PATHS = [
  "MERGE_HEAD",
  "CHERRY_PICK_HEAD",
  "REVERT_HEAD",
  "rebase-merge",
  "rebase-apply",
  "sequencer",
  "BISECT_START",
];

export function resolveSliceFile(
  inputPath: string,
  expectedFilename: "design.md" | "build-design.md",
): ResolvedSliceFile {
  if (!inputPath || inputPath.trim().length === 0) {
    throw new Error(
      `Missing <${expectedFilename}_path>. Expected <project>/.cw/slices/<slice-id>/${expectedFilename}.`,
    );
  }

  let realPath: string;
  try {
    realPath = fs.realpathSync(path.resolve(inputPath));
  } catch {
    throw new Error(`File not found: ${inputPath}`);
  }

  const normalized = realPath.split(path.sep).join("/");
  const escaped = expectedFilename.replace(".", "\\.");
  const pattern = new RegExp(`^(.*)/\\.cw/slices/([^/]+)/${escaped}$`);
  const match = pattern.exec(normalized);
  if (!match || !match[1]) {
    throw new Error(
      `Path must resolve to <project>/.cw/slices/<slice-id>/${expectedFilename} (got "${realPath}").`,
    );
  }

  const sliceId = match[2];
  if (!SLICE_ID_RE.test(sliceId)) {
    throw new Error(
      `Invalid slice_id "${sliceId}". Use lowercase kebab-case matching /^[a-z0-9]+(?:-[a-z0-9]+)*$/.`,
    );
  }

  const projectRoot = match[1].split("/").join(path.sep);
  return {
    projectRoot,
    sliceId,
    relativePath: `.cw/slices/${sliceId}/${expectedFilename}`,
    realPath,
    statePath: path.join(projectRoot, ".cw", "state.json"),
    designPath: path.join(projectRoot, ".cw", "slices", sliceId, "design.md"),
  };
}

export function readUtf8Strict(
  filePath: string,
  label: string,
): { rawBytes: Buffer; text: string } {
  let rawBytes: Buffer;
  try {
    rawBytes = fs.readFileSync(filePath);
  } catch {
    throw new Error(`Cannot read ${label}: ${filePath}`);
  }
  try {
    const text = new TextDecoder("utf-8", { fatal: true }).decode(rawBytes);
    return { rawBytes, text };
  } catch {
    throw new Error(`${label} is not valid UTF-8: ${filePath}`);
  }
}

export function sha256Hex(bytes: Buffer): string {
  return crypto.createHash("sha256").update(bytes).digest("hex");
}

export function loadStateForSlice(
  statePath: string,
  sliceId: string,
): {
  state: StateFile;
  slice: SliceState;
} {
  if (!fs.existsSync(statePath)) {
    throw new Error(
      `Missing .cw/state.json at ${statePath}. Run cw-design approve_design.mjs first.`,
    );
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

  const state = parsed as StateFile;
  const slice = state.slices[sliceId];
  if (!slice || !slice.design?.sha256) {
    throw new Error(
      `Slice "${sliceId}" is not approved in .cw/state.json. Run cw-design approve_design.mjs first.`,
    );
  }
  return { state, slice };
}

export function verifyDesignIntegrity(resolved: ResolvedSliceFile, slice: SliceState): void {
  let realDesignPath: string;
  try {
    realDesignPath = fs.realpathSync(resolved.designPath);
  } catch {
    throw new Error(`Approved design file is missing: ${slice.design.path}`);
  }

  const normalized = realDesignPath.split(path.sep).join("/");
  const expectedSuffix = `/.cw/slices/${resolved.sliceId}/design.md`;
  if (!normalized.endsWith(expectedSuffix)) {
    throw new Error(
      `Design path escapes slice directory via symlink: ${resolved.designPath} -> ${realDesignPath}`,
    );
  }

  const { rawBytes } = readUtf8Strict(realDesignPath, slice.design.path);
  const actualHash = sha256Hex(rawBytes);
  if (actualHash !== slice.design.sha256) {
    throw new Error(
      `Design drift detected for slice "${resolved.sliceId}": ${slice.design.path} SHA-256 (${actualHash.slice(0, 12)}...) does not match locked approval (${slice.design.sha256.slice(0, 12)}...).\n  - Re-approve the edited design via cw-design (approve_design.mjs --supersede) before building.`,
    );
  }
}

export function verifyTraceLock(resolved: ResolvedSliceFile, slice: SliceState): void {
  const lockedTraceHash = slice.design.trace_sha256;
  if (typeof lockedTraceHash !== "string" || lockedTraceHash.length === 0) {
    return;
  }

  const tracePath = path.join(path.dirname(resolved.designPath), "trace.json");
  let realTracePath: string;
  try {
    realTracePath = fs.realpathSync(tracePath);
  } catch {
    throw new Error(
      `Locked design trace file is missing: .cw/slices/${resolved.sliceId}/trace.json`,
    );
  }

  const normalized = realTracePath.split(path.sep).join("/");
  const expectedSuffix = `/.cw/slices/${resolved.sliceId}/trace.json`;
  if (!normalized.endsWith(expectedSuffix)) {
    throw new Error(
      `Trace path escapes slice directory via symlink: ${tracePath} -> ${realTracePath}`,
    );
  }

  const { rawBytes } = readUtf8Strict(realTracePath, `.cw/slices/${resolved.sliceId}/trace.json`);
  const actualHash = sha256Hex(rawBytes);
  if (actualHash !== lockedTraceHash) {
    throw new Error(
      `Trace tampering detected for slice "${resolved.sliceId}": .cw/slices/${resolved.sliceId}/trace.json SHA-256 (${actualHash.slice(0, 12)}...) does not match locked approval (${lockedTraceHash.slice(0, 12)}...).`,
    );
  }
}

export function writeFileAtomically(targetPath: string, content: string): void {
  const dir = path.dirname(targetPath);
  fs.mkdirSync(dir, { recursive: true });
  const tmpPath = path.join(
    dir,
    `.cw-${path.basename(targetPath)}-${process.pid}-${Date.now()}.tmp`,
  );
  try {
    fs.writeFileSync(tmpPath, content, "utf8");
    fs.renameSync(tmpPath, targetPath);
  } catch (error) {
    if (fs.existsSync(tmpPath)) fs.rmSync(tmpPath, { force: true });
    throw error;
  }
}

export function writeStateAtomically(statePath: string, state: StateFile): void {
  writeFileAtomically(statePath, `${JSON.stringify(state, null, 2)}\n`);
}

function runGitRaw(projectRoot: string, args: string[]): string {
  return execFileSync("git", ["-C", projectRoot, ...args], {
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
}

function runGit(projectRoot: string, args: string[]): string {
  return runGitRaw(projectRoot, args).trim();
}

export function readGitInfo(projectRoot: string): { head: string; branch: string | null } {
  let head: string;
  try {
    head = runGit(projectRoot, ["rev-parse", "HEAD"]);
  } catch {
    throw new Error(`Not a valid Git repository with a commit: ${projectRoot}`);
  }

  let branch: string | null = null;
  try {
    branch = runGit(projectRoot, ["symbolic-ref", "--short", "-q", "HEAD"]) || null;
  } catch {
    branch = null;
  }

  return { head, branch };
}

export function assertNoGitOperationInProgress(projectRoot: string): void {
  for (const name of GIT_OPERATION_PATHS) {
    let gitPath: string;
    try {
      gitPath = runGit(projectRoot, ["rev-parse", "--git-path", name]);
    } catch {
      continue;
    }
    const absolute = path.isAbsolute(gitPath) ? gitPath : path.resolve(projectRoot, gitPath);
    if (fs.existsSync(absolute)) {
      throw new Error(
        `A Git operation (${name}) is in progress. Resolve it before verifying or finishing.`,
      );
    }
  }
}

export function assertCleanWorkspaceOutsideCw(projectRoot: string): void {
  let statusOutput: string;
  try {
    // Preserve leading status column space (e.g. " M .cw/state.json") so slice(3) stays aligned.
    statusOutput = runGitRaw(projectRoot, ["status", "--porcelain", "--untracked-files=all"]);
  } catch {
    throw new Error(`Failed to inspect Git status for ${projectRoot}`);
  }

  const dirty = statusOutput
    .split(/\r?\n/)
    .map((line) => line.trimEnd())
    .filter((line) => line.length >= 4)
    .map((line) => {
      const rawPath = line.slice(3).trim();
      const arrowIdx = rawPath.indexOf(" -> ");
      return arrowIdx >= 0 ? rawPath.slice(arrowIdx + 4) : rawPath;
    })
    .filter((filePath) => {
      const unquoted = filePath.replace(/^"|"$/g, "");
      return !unquoted.startsWith(".cw/") && unquoted !== ".cw";
    });

  if (dirty.length > 0) {
    throw new Error(
      `Workspace has uncommitted changes outside .cw/: ${dirty.slice(0, 5).join(", ")}${dirty.length > 5 ? ` (+${dirty.length - 5} more)` : ""}. Commit or stash changes before verifying or finishing.`,
    );
  }
}

export function deriveChangedFiles(
  projectRoot: string,
  baseCommit: string | undefined,
  headCommit: string,
): string[] {
  try {
    const raw =
      baseCommit && baseCommit !== headCommit
        ? runGit(projectRoot, ["diff", "--name-only", `${baseCommit}..${headCommit}`])
        : runGit(projectRoot, ["diff-tree", "--no-commit-id", "--name-only", "-r", headCommit]);
    return raw
      .split(/\r?\n/)
      .map((line) => line.trim())
      .filter((line) => line.length > 0 && !line.startsWith(".cw/"));
  } catch {
    return [];
  }
}
