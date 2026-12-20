#!/usr/bin/env node
import fs from "node:fs";
import { validateDraft } from "./validator.mjs";

function readUtf8Strict(filePath: string): string {
  const bytes = fs.readFileSync(filePath);
  return new TextDecoder("utf-8", { fatal: true }).decode(bytes);
}

function main(argv: string[]): number {
  const draftPath = argv[0];
  if (!draftPath || argv.length !== 1 || draftPath.startsWith("-")) {
    process.stderr.write("Usage: node validate_draft.mjs <draft_path>\n");
    return 1;
  }

  let content: string;
  try {
    content = readUtf8Strict(draftPath);
  } catch (error) {
    const detail = error instanceof Error ? error.message : String(error);
    process.stderr.write(
      `[cw-design:validate] FAILED in ${draftPath}:\n  1. Line 1: Cannot read valid UTF-8 file (${detail}).\nFix the issues above and re-run validate_draft.mjs.\n`,
    );
    return 1;
  }

  const result = validateDraft(content, draftPath);
  if (result.ok) {
    process.stdout.write(`[cw-design:validate] OK (${draftPath})\n`);
    return 0;
  }

  const count = result.issues.length;
  const noun = count === 1 ? "issue" : "issues";
  const lines = result.issues.map(
    (issue, idx) => `  ${idx + 1}. Line ${issue.line}: ${issue.message}`,
  );
  process.stderr.write(
    `[cw-design:validate] FAILED (${count} ${noun}) in ${draftPath}:\n${lines.join("\n")}\nFix the issues above and re-run validate_draft.mjs.\n`,
  );
  return 1;
}

process.exitCode = main(process.argv.slice(2));
