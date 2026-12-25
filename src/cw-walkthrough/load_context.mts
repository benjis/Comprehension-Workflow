#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";
import { parseArgs } from "node:util";
import { type TraceOverview, buildTraceOverview } from "./trace_overview.mjs";

export interface LoadContextOptions {
  targetPath?: string;
  sliceId?: string;
}

export interface WalkthroughContext {
  slice_id: string;
  title: string;
  status: string;
  source_commit: string;
  head_commit: string;
  drifted: boolean;
  branch: string | null;
  changed_files: string[];
  build_design_path: string;
  test_commands: string[];
  trace_path: string | null;
  trace_warning: string | null;
  trace_overview: TraceOverview | null;
}

interface StateFile {
  schema_version: 1;
  active_slice?: string;
  slices: Record<string, SliceRecord>;
}

interface SliceRecord {
  slice_id: string;
  title: string;
  status: string;
  design?: { path?: string };
  build?: {
    source_commit?: string;
    branch?: string;
    changed_files?: string[];
    build_design_path?: string;
    test_commands?: string[];
  };
}

const SLICE_ID_RE = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const STRIPPED_GIT_ENV = [
  "GIT_DIR",
  "GIT_WORK_TREE",
  "GIT_COMMON_DIR",
  "GIT_INDEX_FILE",
  "GIT_OBJECT_DIRECTORY",
  "GIT_ALTERNATE_OBJECT_DIRECTORIES",
  "GIT_NAMESPACE",
  "GIT_QUARANTINE_PATH",
  "GIT_PREFIX",
];

export function loadWalkthroughContext(options: LoadContextOptions = {}): WalkthroughContext {
  // Defensive validation separated from core context assembly
  const { projectRoot, inferredSliceId } = resolveTarget(options.targetPath);
  const state = loadState(path.join(projectRoot, ".cw", "state.json"));
  const sliceId = resolveSliceId(options.sliceId ?? inferredSliceId ?? state.active_slice);
  const slice = validateVerifiedSlice(state, sliceId);

  const build = slice.build as NonNullable<SliceRecord["build"]>;
  const sourceCommit = build.source_commit as string;
  const buildDesignRel = build.build_design_path as string;

  assertSliceArtifactSafe(projectRoot, sliceId, "design.md");
  assertSliceArtifactSafe(projectRoot, sliceId, path.basename(buildDesignRel), buildDesignRel);

  const traceResult = loadOptionalTraceOverview(projectRoot, sliceId);
  const git = readGitInfo(projectRoot);

  return {
    slice_id: sliceId,
    title: slice.title,
    status: slice.status,
    source_commit: sourceCommit,
    head_commit: git.head,
    drifted: git.head !== sourceCommit,
    branch: git.branch ?? build.branch ?? null,
    changed_files: Array.isArray(build.changed_files) ? build.changed_files : [],
    build_design_path: buildDesignRel,
    test_commands: Array.isArray(build.test_commands) ? build.test_commands : [],
    trace_path: traceResult.trace_path,
    trace_warning: traceResult.trace_warning,
    trace_overview: traceResult.trace_overview,
  };
}

function loadOptionalTraceOverview(
  projectRoot: string,
  sliceId: string,
): {
  trace_path: string | null;
  trace_warning: string | null;
  trace_overview: TraceOverview | null;
} {
  const relativeTracePath = `.cw/slices/${sliceId}/trace.json`;
  const absoluteTracePath = path.join(projectRoot, relativeTracePath);

  let hasTraceEntry = false;
  try {
    fs.lstatSync(absoluteTracePath);
    hasTraceEntry = true;
  } catch {
    hasTraceEntry = false;
  }

  if (hasTraceEntry === false) {
    return {
      trace_path: null,
      trace_warning: null,
      trace_overview: null,
    };
  }

  assertSliceArtifactSafe(projectRoot, sliceId, "trace.json");

  let parsedTrace: unknown;
  try {
    const rawContent = fs.readFileSync(absoluteTracePath, "utf8");
    parsedTrace = JSON.parse(rawContent);
  } catch (error) {
    let detail = String(error);
    if (error instanceof Error) {
      detail = error.message;
    }
    return {
      trace_path: relativeTracePath,
      trace_warning: `Skipped Traceability Overview: trace.json is malformed JSON (${detail}).`,
      trace_overview: null,
    };
  }

  const overviewOutcome = buildTraceOverview(parsedTrace);
  if (overviewOutcome.ok === false) {
    return {
      trace_path: relativeTracePath,
      trace_warning: overviewOutcome.warning,
      trace_overview: null,
    };
  }

  return {
    trace_path: relativeTracePath,
    trace_warning: null,
    trace_overview: overviewOutcome.overview,
  };
}

function resolveTarget(targetPath: string | undefined): {
  projectRoot: string;
  inferredSliceId?: string;
} {
  const resolved = path.resolve(targetPath ?? process.cwd());
  let realPath: string;
  try {
    realPath = fs.realpathSync(resolved);
  } catch {
    throw new Error(`Target path not found: ${targetPath ?? process.cwd()}`);
  }

  const stat = fs.statSync(realPath);
  if (stat.isDirectory()) {
    return { projectRoot: realPath };
  }

  const normalized = realPath.split(path.sep).join("/");
  const match = /^(.*)\/\.cw\/slices\/([^/]+)\/(?:build-design|design)\.md$/.exec(normalized);
  if (!match || !match[1]) {
    throw new Error(
      `File path must point to <project>/.cw/slices/<slice-id>/(build-design|design).md (got "${realPath}").`,
    );
  }

  return {
    projectRoot: match[1].split("/").join(path.sep),
    inferredSliceId: match[2],
  };
}

function resolveSliceId(candidate: string | undefined): string {
  if (!candidate || !SLICE_ID_RE.test(candidate)) {
    throw new Error(
      "Could not determine a valid kebab-case slice_id. Pass --slice <slice-id> or point to .cw/slices/<slice-id>/build-design.md.",
    );
  }
  return candidate;
}

function loadState(statePath: string): StateFile {
  if (!fs.existsSync(statePath)) {
    throw new Error(
      `Missing .cw/state.json at ${statePath}.\n  - Ask cw-walkthrough to explain a specific file, method, commit, or diff directly instead.`,
    );
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(fs.readFileSync(statePath, "utf8"));
  } catch (error) {
    const detail = error instanceof Error ? error.message : String(error);
    throw new Error(`Existing .cw/state.json is malformed JSON (${detail}).`);
  }

  if (
    typeof parsed !== "object" ||
    parsed === null ||
    (parsed as { schema_version?: unknown }).schema_version !== 1 ||
    typeof (parsed as { slices?: unknown }).slices !== "object" ||
    (parsed as { slices?: unknown }).slices === null
  ) {
    throw new Error("Existing .cw/state.json has an unsupported schema_version or structure.");
  }

  return parsed as StateFile;
}

function validateVerifiedSlice(state: StateFile, sliceId: string): SliceRecord {
  const slice = state.slices[sliceId];
  if (!slice) {
    throw new Error(`Slice "${sliceId}" not found in .cw/state.json.`);
  }

  const sourceCommit = slice.build?.source_commit;
  const buildDesignPath = slice.build?.build_design_path;
  if (
    typeof sourceCommit !== "string" ||
    sourceCommit.length === 0 ||
    typeof buildDesignPath !== "string" ||
    buildDesignPath.length === 0
  ) {
    throw new Error(
      `Slice "${sliceId}" has not been verified by cw-build (missing build.source_commit or build.build_design_path).\n  - Run cw-build first, or ask cw-walkthrough to explain a specific file, method, commit, or diff directly.`,
    );
  }

  return slice;
}

function assertSliceArtifactSafe(
  projectRoot: string,
  sliceId: string,
  filename: string,
  relativeOverride?: string,
): void {
  const relative = relativeOverride ?? `.cw/slices/${sliceId}/${filename}`;
  const expectedRel = `.cw/slices/${sliceId}/${filename}`;
  if (relative !== expectedRel) {
    throw new Error(
      `Artifact path "${relative}" is outside the slice directory (expected "${expectedRel}").`,
    );
  }

  const candidate = path.join(projectRoot, relative);
  let realCandidate: string;
  try {
    realCandidate = fs.realpathSync(candidate);
  } catch {
    throw new Error(`Required slice artifact is missing: ${relative}`);
  }

  const normalized = realCandidate.split(path.sep).join("/");
  const expectedSuffix = `/.cw/slices/${sliceId}/${filename}`;
  if (!normalized.endsWith(expectedSuffix)) {
    throw new Error(
      `Artifact path escapes slice directory via symlink: ${relative} -> ${realCandidate}`,
    );
  }
}

function sanitizedGitEnv(): NodeJS.ProcessEnv {
  const env: NodeJS.ProcessEnv = { ...process.env, GIT_NO_REPLACE_OBJECTS: "1" };
  for (const key of STRIPPED_GIT_ENV) {
    delete env[key];
  }
  return env;
}

function runGit(projectRoot: string, args: string[]): string {
  return execFileSync("git", ["-C", projectRoot, ...args], {
    env: sanitizedGitEnv(),
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  }).trim();
}

function readGitInfo(projectRoot: string): { head: string; branch: string | null } {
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

function main(argv: string[]): number {
  try {
    const parsed = parseArgs({
      args: argv,
      allowPositionals: true,
      options: {
        slice: { type: "string" },
      },
    });
    if (parsed.positionals.length > 1) {
      throw new Error("Usage: node load_context.mjs [<project_root|artifact_path>] [--slice <id>]");
    }

    const context = loadWalkthroughContext({
      targetPath: parsed.positionals[0],
      sliceId: parsed.values.slice,
    });
    process.stdout.write(`${JSON.stringify(context, null, 2)}\n`);
    return 0;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`[cw-walkthrough:context] FAILED:\n  - ${message}\n`);
    return 1;
  }
}

function isDirectCliExecution(): boolean {
  if (!process.argv[1]) {
    return false;
  }
  try {
    const realEntryPath = fs.realpathSync(path.resolve(process.argv[1]));
    return import.meta.url === pathToFileURL(realEntryPath).href;
  } catch {
    return import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href;
  }
}

if (isDirectCliExecution()) {
  process.exitCode = main(process.argv.slice(2));
}
