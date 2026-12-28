#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import {
  loadStateForSlice,
  readGitInfo,
  resolveSliceFile,
  verifyDesignIntegrity,
  writeStateAtomically,
} from "./state.mjs";

export interface StartBuildOptions {
  draftPath: string;
}

export interface StartBuildResult {
  slice_id: string;
  status: "implementing";
  design_path: string;
  design_revision: number;
  branch: string | null;
  head_commit: string;
}

const PERMITTED_STATUSES = new Set(["design_approved", "implementing", "verified"]);

export function startBuild(options: StartBuildOptions): StartBuildResult {
  // Defensive validation separated from core state transition
  const resolved = resolveSliceFile(options.draftPath, "design.md");
  const { state, slice } = loadStateForSlice(resolved.statePath, resolved.sliceId);

  if (!PERMITTED_STATUSES.has(slice.status)) {
    throw new Error(
      `Slice "${resolved.sliceId}" has status "${slice.status}" and cannot start build. If revising a completed slice, re-approve via cw-design (approve_design.mjs --supersede) first.`,
    );
  }

  verifyDesignIntegrity(resolved, slice);
  const git = readGitInfo(resolved.projectRoot);

  // Core business logic: preserve existing build metadata/base_commit on resume or Refine
  const existingBuild = slice.build ?? {};
  const baseCommit =
    typeof existingBuild.base_commit === "string" && existingBuild.base_commit.length > 0
      ? existingBuild.base_commit
      : git.head;

  slice.status = "implementing";
  slice.build = {
    ...existingBuild,
    base_commit: baseCommit,
  };
  state.active_slice = resolved.sliceId;
  state.slices[resolved.sliceId] = slice;
  writeStateAtomically(resolved.statePath, state);

  return {
    slice_id: resolved.sliceId,
    status: "implementing",
    design_path: slice.design.path,
    design_revision: slice.design.revision,
    branch: git.branch,
    head_commit: git.head,
  };
}

function main(argv: string[]): number {
  try {
    const parsed = parseArgs({
      args: argv,
      allowPositionals: true,
      options: {},
    });
    if (parsed.positionals.length !== 1) {
      throw new Error("Usage: node start_build.mjs <draft_path>");
    }

    const result = startBuild({ draftPath: parsed.positionals[0] });
    process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
    return 0;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`[cw-build:start] FAILED:\n  - ${message}\n`);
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
