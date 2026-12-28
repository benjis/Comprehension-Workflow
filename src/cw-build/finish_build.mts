#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import {
  assertCleanWorkspaceOutsideCw,
  assertNoGitOperationInProgress,
  loadStateForSlice,
  readGitInfo,
  readUtf8Strict,
  resolveSliceFile,
  verifyDesignIntegrity,
  writeFileAtomically,
  writeStateAtomically,
} from "./state.mjs";
import { validateBuildDesignMarkdown } from "./verify_build_design.mjs";

export interface FinishBuildOptions {
  buildDesignPath: string;
  exportDoc?: boolean;
}

export interface FinishBuildResult {
  slice_id: string;
  status: "completed";
  completed_at: string;
  exported_doc?: string;
}

export function finishBuild(options: FinishBuildOptions): FinishBuildResult {
  // Defensive validation separated from core completion lock
  const resolved = resolveSliceFile(options.buildDesignPath, "build-design.md");
  const { state, slice } = loadStateForSlice(resolved.statePath, resolved.sliceId);

  if (slice.status !== "verified" && slice.status !== "completed") {
    throw new Error(
      `Slice "${resolved.sliceId}" has status "${slice.status}" (expected "verified").\n  - Run Independent Verification and verify_build_design.mjs before finishing.`,
    );
  }

  verifyDesignIntegrity(resolved, slice);
  assertNoGitOperationInProgress(resolved.projectRoot);
  const git = readGitInfo(resolved.projectRoot);
  assertCleanWorkspaceOutsideCw(resolved.projectRoot);

  const verifiedCommit = slice.build?.source_commit;
  if (!verifiedCommit || verifiedCommit !== git.head) {
    throw new Error(
      `Git HEAD "${git.head}" does not match verified source_commit "${verifiedCommit ?? "missing"}".\n  - Re-run Independent Verification and verify_build_design.mjs before finishing.`,
    );
  }

  const { text } = readUtf8Strict(resolved.realPath, resolved.relativePath);
  const validation = validateBuildDesignMarkdown(text, {
    expectedRevision: slice.design.revision,
    expectedCommit: git.head,
  });
  if (!validation.ok) {
    const first = validation.issues[0];
    throw new Error(
      `build-design.md validation failed (${validation.issues.length} issue(s)) — e.g., Line ${first.line}: ${first.message}\n  - Fix ${resolved.relativePath} and re-run verify_build_design.mjs.`,
    );
  }

  // Core business logic: idempotent completion lock & optional docs/designs/ export
  const existingCompletedAt = slice.build?.completed_at;
  const completedAt =
    slice.status === "completed" && typeof existingCompletedAt === "string"
      ? existingCompletedAt
      : new Date().toISOString();

  slice.status = "completed";
  slice.build = {
    ...(slice.build ?? {}),
    completed_at: completedAt,
  };
  state.active_slice = resolved.sliceId;
  state.slices[resolved.sliceId] = slice;
  writeStateAtomically(resolved.statePath, state);

  const result: FinishBuildResult = {
    slice_id: resolved.sliceId,
    status: "completed",
    completed_at: completedAt,
  };

  if (options.exportDoc) {
    const exportRel = `docs/designs/${resolved.sliceId}.md`;
    const exportAbs = path.join(resolved.projectRoot, exportRel);
    writeFileAtomically(exportAbs, text);
    result.exported_doc = exportRel;
  }

  return result;
}

function main(argv: string[]): number {
  try {
    const parsed = parseArgs({
      args: argv,
      allowPositionals: true,
      options: {
        "export-doc": { type: "boolean", default: false },
      },
    });
    if (parsed.positionals.length !== 1) {
      throw new Error("Usage: node finish_build.mjs <build_design_path> [--export-doc]");
    }

    const result = finishBuild({
      buildDesignPath: parsed.positionals[0],
      exportDoc: parsed.values["export-doc"],
    });
    process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
    return 0;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`[cw-build:finish] FAILED:\n  - ${message}\n`);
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
