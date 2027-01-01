#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import {
  type SliceState,
  assertCleanWorkspaceOutsideCw,
  assertNoGitOperationInProgress,
  deriveChangedFiles,
  loadStateForSlice,
  readGitInfo,
  readUtf8Strict,
  resolveSliceFile,
  verifyDesignIntegrity,
  writeStateAtomically,
} from "./state.mjs";

export interface ValidationIssue {
  line: number;
  message: string;
}

export interface ValidationResult {
  ok: boolean;
  issues: ValidationIssue[];
}

export interface ValidateBuildDesignOptions {
  expectedRevision: number;
  expectedCommit: string;
}

export interface VerifyBuildDesignOptions {
  buildDesignPath: string;
  testCommands: string[];
  tested: number;
  gaps: number;
  changedFiles?: string[];
  skipTestExec?: boolean;
  testTimeoutMs?: number;
}

const PRESERVED_SECTIONS = [
  { id: "goal", en: "Goal & Scope", zh: "目标与范围" },
  { id: "usage", en: "Usage", zh: "用法" },
  { id: "rules", en: "Business Rules", zh: "核心业务逻辑" },
  { id: "assumptions", en: "Assumptions & Trade-offs", zh: "前提与关键取舍" },
  { id: "architecture", en: "Architecture & Data", zh: "架构与数据" },
];

const NEEDS_ATTENTION_HEADING = {
  en: "Needs Attention",
  zh: "需人工关注",
};
const STRUCTURAL_DELTA_HEADING = {
  en: "Structural Delta",
  zh: "结构偏差",
};
const VERIFICATION_HEADING = {
  en: "Verification & Coverage",
  zh: "验证与覆盖",
};
const DELIVERED_FILES_HEADING = {
  en: "Delivered Files",
  zh: "交付文件",
};
const TEMPLATE_PLACEHOLDER_RE = /\{\{[^{}\n]+\}\}/;
const APPROVED_DESIGN_RE = /Approved Design[^\r\n]*?(?:revision\s+|v)(\d+)/i;
const SOURCE_COMMIT_RE = /Source Commit[^\r\n]*?\b([0-9a-f]{40})\b/i;
const MACHINE_EVIDENCE_SUMMARY = "Machine-Verified Evidence (Not Required for Human Review)";
const CONSTRUCTION_GUARDRAIL_RE = /<summary>\s*Agent Guardrails\b/i;

export function validateBuildDesignMarkdown(
  content: string,
  options: ValidateBuildDesignOptions,
): ValidationResult {
  const issues: ValidationIssue[] = [];
  if (content.trim().length === 0) {
    return { ok: false, issues: [{ line: 1, message: "build-design.md is empty." }] };
  }

  const lines = content.split(/\r?\n/);
  const codeBlockLines = findCodeBlockLines(lines);

  validateMetadataHeader(content, lines, options, issues);
  const h2Headings = collectH2Headings(lines, codeBlockLines);
  validateNeedsAttentionSection(lines, h2Headings, issues);
  validateRequiredBuildSections(h2Headings, issues);
  validateVerificationSection(lines, h2Headings, codeBlockLines, issues);
  validateDeliveredFilesSection(lines, h2Headings, issues);
  validatePreservedDesignSections(h2Headings, issues);
  validateNoConstructionGuardrails(lines, codeBlockLines, issues);
  validatePlaceholders(lines, codeBlockLines, issues);
  validateHtmlTags(lines, codeBlockLines, issues);

  issues.sort((a, b) => a.line - b.line);
  return { ok: issues.length === 0, issues };
}

export function verifyBuildDesign(options: VerifyBuildDesignOptions): SliceState {
  // Defensive validation separated from core state transition
  validateVerifyOptions(options);
  const resolved = resolveSliceFile(options.buildDesignPath, "build-design.md");
  const { state, slice } = loadStateForSlice(resolved.statePath, resolved.sliceId);
  verifyDesignIntegrity(resolved, slice);
  assertNoGitOperationInProgress(resolved.projectRoot);
  const git = readGitInfo(resolved.projectRoot);
  assertCleanWorkspaceOutsideCw(resolved.projectRoot);

  const { text } = readUtf8Strict(resolved.realPath, resolved.relativePath);
  const validation = validateBuildDesignMarkdown(text, {
    expectedRevision: slice.design.revision,
    expectedCommit: git.head,
  });
  if (!validation.ok) {
    const formatted = validation.issues
      .map((issue, idx) => `  ${idx + 1}. Line ${issue.line}: ${issue.message}`)
      .join("\n");
    throw new Error(
      `(${validation.issues.length} issue${validation.issues.length === 1 ? "" : "s"}) in ${resolved.relativePath}:\n${formatted}\nFix the issues above and re-run verify_build_design.mjs.`,
    );
  }

  const detectedGapCount = countVisibleVerificationGaps(text);
  if (detectedGapCount > options.gaps) {
    throw new Error(
      `--gaps ${options.gaps} contradicts ${resolved.relativePath}: found ${detectedGapCount} visible ⚠️ gap item(s) under Verification & Coverage.`,
    );
  }

  const trimmedTestCommands = options.testCommands.map((command) => command.trim());
  if (options.skipTestExec !== true) {
    executeTestCommands(trimmedTestCommands, resolved.projectRoot, options.testTimeoutMs);
  }

  // Core business logic: record verified build metadata atomically
  const existingBuild = slice.build ?? {};
  const baseCommit =
    typeof existingBuild.base_commit === "string" ? existingBuild.base_commit : undefined;
  const changedFiles =
    options.changedFiles && options.changedFiles.length > 0
      ? options.changedFiles
      : deriveChangedFiles(resolved.projectRoot, baseCommit, git.head);

  slice.status = "verified";
  slice.build = {
    ...existingBuild,
    base_commit: baseCommit ?? git.head,
    branch: git.branch ?? "",
    source_commit: git.head,
    changed_files: changedFiles,
    build_design_path: resolved.relativePath,
    test_commands: trimmedTestCommands,
    coverage: { tested: options.tested, gaps: options.gaps },
    verified_at: new Date().toISOString(),
  };
  state.active_slice = resolved.sliceId;
  state.slices[resolved.sliceId] = slice;
  writeStateAtomically(resolved.statePath, state);
  return slice;
}

function validateVerifyOptions(options: VerifyBuildDesignOptions): void {
  if (!Array.isArray(options.testCommands) || options.testCommands.length === 0) {
    throw new Error("Supply at least one non-empty --test <command> argument.");
  }
  for (const command of options.testCommands) {
    if (typeof command !== "string" || command.trim().length === 0) {
      throw new Error("Every --test <command> argument must be a non-empty string.");
    }
  }
  if (!Number.isInteger(options.tested) || options.tested < 0) {
    throw new Error("--tested must be a non-negative integer.");
  }
  if (!Number.isInteger(options.gaps) || options.gaps < 0) {
    throw new Error("--gaps must be a non-negative integer.");
  }
}

function findCodeBlockLines(lines: string[]): Set<number> {
  const result = new Set<number>();
  let fenceMarker: string | null = null;
  for (let i = 0; i < lines.length; i += 1) {
    const lineNo = i + 1;
    const line = lines[i];
    if (fenceMarker) {
      result.add(lineNo);
      const closeRe = new RegExp(`^\\s*${fenceMarker}{3,}\\s*$`);
      if (closeRe.test(line)) fenceMarker = null;
      continue;
    }
    const openMatch = /^\s*(`{3,}|~{3,})/.exec(line);
    if (openMatch) {
      result.add(lineNo);
      fenceMarker = openMatch[1][0];
    }
  }
  return result;
}

function stripInlineCode(line: string): string {
  return line.replace(/`[^`]*`/g, "");
}

function collectH2Headings(
  lines: string[],
  codeBlockLines: Set<number>,
): Array<{ line: number; text: string }> {
  const headings: Array<{ line: number; text: string }> = [];
  for (let i = 0; i < lines.length; i += 1) {
    const lineNo = i + 1;
    if (codeBlockLines.has(lineNo)) continue;
    const match = /^##\s+(.+?)\s*$/.exec(lines[i]);
    if (match) headings.push({ line: lineNo, text: match[1].trim() });
  }
  return headings;
}

function validateMetadataHeader(
  content: string,
  lines: string[],
  options: ValidateBuildDesignOptions,
  issues: ValidationIssue[],
): void {
  const revMatch = APPROVED_DESIGN_RE.exec(content);
  if (!revMatch || Number(revMatch[1]) !== options.expectedRevision) {
    const line = findLine(lines, /Approved Design/i) || 1;
    issues.push({
      line,
      message: `Approved Design metadata must match revision ${options.expectedRevision}.`,
    });
  }

  const commitMatch = SOURCE_COMMIT_RE.exec(content);
  const line = findLine(lines, /Source Commit/i) || 1;
  if (!commitMatch) {
    issues.push({
      line,
      message: `Missing full 40-character Source Commit SHA (expected "${options.expectedCommit}").`,
    });
  } else if (commitMatch[1].toLowerCase() !== options.expectedCommit.toLowerCase()) {
    issues.push({
      line,
      message: `Source Commit "${commitMatch[1]}" does not match current git HEAD "${options.expectedCommit}". Commit changes or refresh Source Commit.`,
    });
  }
}

function validateNeedsAttentionSection(
  lines: string[],
  h2Headings: Array<{ line: number; text: string }>,
  issues: ValidationIssue[],
): void {
  const needsAttention = h2Headings.find((heading) =>
    matchesHeading(heading.text, NEEDS_ATTENTION_HEADING.en, NEEDS_ATTENTION_HEADING.zh),
  );
  if (!needsAttention) {
    issues.push({
      line: 1,
      message: `Missing required top section "## ${NEEDS_ATTENTION_HEADING.en}" (or "## ${NEEDS_ATTENTION_HEADING.zh}") before "## ${STRUCTURAL_DELTA_HEADING.en}" / "## ${STRUCTURAL_DELTA_HEADING.zh}".`,
    });
    return;
  }

  const firstHeading = h2Headings[0];
  const structuralDelta = h2Headings.find((heading) =>
    matchesHeading(heading.text, STRUCTURAL_DELTA_HEADING.en, STRUCTURAL_DELTA_HEADING.zh),
  );
  const isFirstSection = firstHeading !== undefined && firstHeading.line === needsAttention.line;
  const isAfterStructuralDelta =
    structuralDelta !== undefined && needsAttention.line > structuralDelta.line;

  if (!isFirstSection || isAfterStructuralDelta) {
    issues.push({
      line: needsAttention.line,
      message: `Section "## ${NEEDS_ATTENTION_HEADING.en}" (or "## ${NEEDS_ATTENTION_HEADING.zh}") must be the first ## section before "## ${STRUCTURAL_DELTA_HEADING.en}" / "## ${STRUCTURAL_DELTA_HEADING.zh}".`,
    });
  }

  const nextSection = h2Headings.find((heading) => heading.line > needsAttention.line);
  let endLine = lines.length + 1;
  if (nextSection !== undefined) {
    endLine = nextSection.line;
  }
  const body = lines
    .slice(needsAttention.line, endLine - 1)
    .join("\n")
    .trim();
  if (body.length === 0) {
    issues.push({
      line: needsAttention.line,
      message: `Section "## ${NEEDS_ATTENTION_HEADING.en}" (or "## ${NEEDS_ATTENTION_HEADING.zh}") must not be empty.`,
    });
  }
}

function validateRequiredBuildSections(
  h2Headings: Array<{ line: number; text: string }>,
  issues: ValidationIssue[],
): void {
  for (const spec of [STRUCTURAL_DELTA_HEADING, VERIFICATION_HEADING]) {
    if (!h2Headings.some((h) => matchesHeading(h.text, spec.en, spec.zh))) {
      issues.push({
        line: 1,
        message: `Missing required section "## ${spec.en}" (or "## ${spec.zh}").`,
      });
    }
  }
}

function validateVerificationSection(
  lines: string[],
  h2Headings: Array<{ line: number; text: string }>,
  codeBlockLines: Set<number>,
  issues: ValidationIssue[],
): void {
  const section = h2Headings.find((h) =>
    matchesHeading(h.text, VERIFICATION_HEADING.en, VERIFICATION_HEADING.zh),
  );
  if (!section) return;

  const nextSection = h2Headings.find((h) => h.line > section.line);
  const endLine = nextSection ? nextSection.line : lines.length + 1;
  const sliceLines = lines.slice(section.line, endLine - 1);
  const body = sliceLines.join("\n");

  const summaryIdx = sliceLines.findIndex((line, offset) => {
    const lineNo = section.line + offset + 1;
    return !codeBlockLines.has(lineNo) && line.includes(MACHINE_EVIDENCE_SUMMARY);
  });

  if (summaryIdx < 0) {
    issues.push({
      line: section.line,
      message: `Missing <details><summary>${MACHINE_EVIDENCE_SUMMARY}</summary> block under "## ${VERIFICATION_HEADING.en}" / "## ${VERIFICATION_HEADING.zh}".`,
    });
  } else {
    const closeIdx = sliceLines.findIndex(
      (line, idx) => idx > summaryIdx && line.includes("</details>"),
    );
    const inner = sliceLines
      .slice(summaryIdx + 1, closeIdx >= 0 ? closeIdx : sliceLines.length)
      .join("\n")
      .trim();
    if (inner.length === 0) {
      issues.push({
        line: section.line + summaryIdx + 1,
        message: `The <details><summary>${MACHINE_EVIDENCE_SUMMARY}</summary> block must not be empty.`,
      });
    }
  }

  const evidenceDetailsStartIdx = findMachineEvidenceDetailsStart(
    sliceLines,
    section.line,
    summaryIdx,
    codeBlockLines,
  );
  let visibleEndIdx = sliceLines.length;
  if (evidenceDetailsStartIdx >= 0) {
    visibleEndIdx = evidenceDetailsStartIdx;
  }

  for (let offset = 0; offset < visibleEndIdx; offset += 1) {
    const lineNo = section.line + offset + 1;
    if (codeBlockLines.has(lineNo)) {
      continue;
    }
    const strippedLine = stripInlineCode(sliceLines[offset]);
    if (/<details\b/i.test(strippedLine)) {
      issues.push({
        line: lineNo,
        message: `Do not collapse the verification matrix under "## ${VERIFICATION_HEADING.en}" / "## ${VERIFICATION_HEADING.zh}" with <details>; only "${MACHINE_EVIDENCE_SUMMARY}" may be collapsed.`,
      });
    }
  }

  const humanPortion = summaryIdx >= 0 ? sliceLines.slice(0, summaryIdx).join("\n") : body;
  const hasMarkedBullet = humanPortion.split(/\r?\n/).some((rawLine) => {
    const trimmed = rawLine.trim();
    const isBullet = /^[-*+]\s+/.test(trimmed);
    const hasMarker = trimmed.includes("✅") || trimmed.includes("⚠️");
    return isBullet && hasMarker;
  });
  if (!hasMarkedBullet) {
    issues.push({
      line: section.line,
      message: `Visible section under "## ${VERIFICATION_HEADING.en}" / "## ${VERIFICATION_HEADING.zh}" must contain at least one list item marked with ✅ or ⚠️.`,
    });
  }
}

function findMachineEvidenceDetailsStart(
  sliceLines: string[],
  sectionLine: number,
  summaryIdx: number,
  codeBlockLines: Set<number>,
): number {
  if (summaryIdx < 0) {
    return -1;
  }

  const summaryLineNo = sectionLine + summaryIdx + 1;
  if (
    !codeBlockLines.has(summaryLineNo) &&
    /<details\b/i.test(stripInlineCode(sliceLines[summaryIdx]))
  ) {
    return summaryIdx;
  }

  for (let idx = summaryIdx - 1; idx >= 0; idx -= 1) {
    const lineNo = sectionLine + idx + 1;
    if (codeBlockLines.has(lineNo)) {
      continue;
    }
    const strippedLine = stripInlineCode(sliceLines[idx]).trim();
    if (strippedLine.length === 0) {
      continue;
    }
    if (/<details\b/i.test(strippedLine)) {
      return idx;
    }
    return summaryIdx;
  }

  return summaryIdx;
}

function matchesHeading(actual: string, en: string, zh: string): boolean {
  const normalized = actual.replace(/\s*[（(].*[)）]\s*$/, "").trim();
  return normalized === en || normalized === zh;
}

function validateDeliveredFilesSection(
  lines: string[],
  h2Headings: Array<{ line: number; text: string }>,
  issues: ValidationIssue[],
): void {
  const delivered = h2Headings.find((h) =>
    matchesHeading(h.text, DELIVERED_FILES_HEADING.en, DELIVERED_FILES_HEADING.zh),
  );
  if (!delivered) {
    issues.push({
      line: 1,
      message: `Missing required section "## ${DELIVERED_FILES_HEADING.en}" (or "## ${DELIVERED_FILES_HEADING.zh}") right after "## ${VERIFICATION_HEADING.en}" / "## ${VERIFICATION_HEADING.zh}".`,
    });
    return;
  }

  const verification = h2Headings.find((h) =>
    matchesHeading(h.text, VERIFICATION_HEADING.en, VERIFICATION_HEADING.zh),
  );
  if (verification && delivered.line < verification.line) {
    issues.push({
      line: delivered.line,
      message: `Section "## ${DELIVERED_FILES_HEADING.en}" (or "## ${DELIVERED_FILES_HEADING.zh}") must appear after "## ${VERIFICATION_HEADING.en}" / "## ${VERIFICATION_HEADING.zh}".`,
    });
  }

  const firstPreserved = h2Headings.find((h) =>
    PRESERVED_SECTIONS.some((spec) => matchesHeading(h.text, spec.en, spec.zh)),
  );
  if (firstPreserved && delivered.line > firstPreserved.line) {
    issues.push({
      line: delivered.line,
      message: `Section "## ${DELIVERED_FILES_HEADING.en}" (or "## ${DELIVERED_FILES_HEADING.zh}") must appear before the preserved design sections.`,
    });
  }

  const nextSection = h2Headings.find((h) => h.line > delivered.line);
  const endLine = nextSection ? nextSection.line : lines.length + 1;
  const body = lines
    .slice(delivered.line, endLine - 1)
    .join("\n")
    .trim();
  if (body.length === 0) {
    issues.push({
      line: delivered.line,
      message: `Section "## ${DELIVERED_FILES_HEADING.en}" (or "## ${DELIVERED_FILES_HEADING.zh}") must list delivered files.`,
    });
  }
}

function validatePreservedDesignSections(
  h2Headings: Array<{ line: number; text: string }>,
  issues: ValidationIssue[],
): void {
  let previousLine = 0;
  let previousLabel = "";

  for (const spec of PRESERVED_SECTIONS) {
    const matched = h2Headings.find((h) => matchesHeading(h.text, spec.en, spec.zh));
    if (!matched) {
      issues.push({
        line: previousLine || 1,
        message: `Missing preserved section "## ${spec.en}" (or "## ${spec.zh}") from approved design.md — build-design.md must preserve the complete v0.7.1 design.`,
      });
      continue;
    }
    if (matched.line < previousLine) {
      issues.push({
        line: matched.line,
        message: `Preserved section order invalid — expected "${previousLabel}" before "## ${spec.en}" (or "## ${spec.zh}").`,
      });
    }
    previousLine = matched.line;
    previousLabel = `## ${spec.en} / ## ${spec.zh}`;
  }
}

function validateNoConstructionGuardrails(
  lines: string[],
  codeBlockLines: Set<number>,
  issues: ValidationIssue[],
): void {
  for (let i = 0; i < lines.length; i += 1) {
    const lineNo = i + 1;
    if (codeBlockLines.has(lineNo)) {
      continue;
    }
    const stripped = stripInlineCode(lines[i]);
    if (CONSTRUCTION_GUARDRAIL_RE.test(stripped)) {
      issues.push({
        line: lineNo,
        message:
          "Strip construction-phase <summary>Agent Guardrails: ...</summary> blocks from build-design.md.",
      });
    }
  }
}

function validatePlaceholders(
  lines: string[],
  codeBlockLines: Set<number>,
  issues: ValidationIssue[],
): void {
  for (let i = 0; i < lines.length; i += 1) {
    const lineNo = i + 1;
    if (codeBlockLines.has(lineNo)) continue;
    const match = TEMPLATE_PLACEHOLDER_RE.exec(stripInlineCode(lines[i]));
    if (match) {
      issues.push({
        line: lineNo,
        message: `Unfilled template placeholder "${match[0]}". Replace with concrete content.`,
      });
    }
  }
}

function validateHtmlTags(
  lines: string[],
  codeBlockLines: Set<number>,
  issues: ValidationIssue[],
): void {
  let detailsOpen = 0;
  let detailsClose = 0;
  let summaryOpen = 0;
  let summaryClose = 0;
  let lastDetailsLine = 1;
  let lastSummaryLine = 1;

  for (let i = 0; i < lines.length; i += 1) {
    const lineNo = i + 1;
    if (codeBlockLines.has(lineNo)) continue;
    const line = stripInlineCode(lines[i]);

    const dOpen = (line.match(/<details\b[^>]*>/gi) ?? []).length;
    const dClose = (line.match(/<\/details>/gi) ?? []).length;
    if (dOpen > 0 || dClose > 0) lastDetailsLine = lineNo;
    detailsOpen += dOpen;
    detailsClose += dClose;

    const sOpen = (line.match(/<summary\b[^>]*>/gi) ?? []).length;
    const sClose = (line.match(/<\/summary>/gi) ?? []).length;
    if (sOpen > 0 || sClose > 0) lastSummaryLine = lineNo;
    summaryOpen += sOpen;
    summaryClose += sClose;
  }

  if (detailsOpen !== detailsClose) {
    issues.push({
      line: lastDetailsLine,
      message: `Unbalanced <details> tags (${detailsOpen} opened, ${detailsClose} closed).`,
    });
  }
  if (summaryOpen !== summaryClose) {
    issues.push({
      line: lastSummaryLine,
      message: `Unbalanced <summary> tags (${summaryOpen} opened, ${summaryClose} closed).`,
    });
  }
}

function findLine(lines: string[], pattern: RegExp): number | null {
  const idx = lines.findIndex((line) => pattern.test(line));
  return idx >= 0 ? idx + 1 : null;
}

function parseNonNegativeInt(raw: string | undefined, flag: string): number {
  if (raw === undefined || !/^\d+$/.test(raw)) {
    throw new Error(`Missing or invalid ${flag} value (expected non-negative integer).`);
  }
  return Number.parseInt(raw, 10);
}

const DEFAULT_TEST_TIMEOUT_MS = 300_000;

export function countVisibleVerificationGaps(content: string): number {
  const lines = content.split(/\r?\n/);
  const codeBlockLines = findCodeBlockLines(lines);
  const h2Headings = collectH2Headings(lines, codeBlockLines);
  const section = h2Headings.find((heading) =>
    matchesHeading(heading.text, VERIFICATION_HEADING.en, VERIFICATION_HEADING.zh),
  );
  if (!section) {
    return 0;
  }

  const nextSection = h2Headings.find((heading) => heading.line > section.line);
  const endLine = nextSection ? nextSection.line : lines.length + 1;
  const sliceLines = lines.slice(section.line, endLine - 1);
  const summaryIdx = sliceLines.findIndex((line, offset) => {
    const lineNo = section.line + offset + 1;
    return !codeBlockLines.has(lineNo) && line.includes(MACHINE_EVIDENCE_SUMMARY);
  });
  const evidenceStartIdx = findMachineEvidenceDetailsStart(
    sliceLines,
    section.line,
    summaryIdx,
    codeBlockLines,
  );
  const visibleLimit = evidenceStartIdx >= 0 ? evidenceStartIdx : sliceLines.length;

  let gaps = 0;
  for (let offset = 0; offset < visibleLimit; offset += 1) {
    const lineNo = section.line + offset + 1;
    if (codeBlockLines.has(lineNo)) {
      continue;
    }
    const trimmed = stripInlineCode(sliceLines[offset]).trim();
    const isBulletGap = /^[-*+]\s+/.test(trimmed) && trimmed.includes("⚠️");
    const isTableGap =
      /^\|.+\|$/.test(trimmed) && !/^\|[\s|:-]+\|$/.test(trimmed) && trimmed.includes("⚠️");
    if (isBulletGap || isTableGap) {
      gaps += 1;
    }
  }
  return gaps;
}

function executeTestCommands(commands: string[], projectRoot: string, timeoutMs?: number): void {
  const effectiveTimeout =
    typeof timeoutMs === "number" && timeoutMs > 0 ? timeoutMs : DEFAULT_TEST_TIMEOUT_MS;
  for (const command of commands) {
    const proc = spawnSync(command, {
      shell: true,
      cwd: projectRoot,
      encoding: "utf8",
      timeout: effectiveTimeout,
    });
    if (proc.error !== undefined) {
      throw new Error(`Test command failed to run ("${command}"): ${proc.error.message}`);
    }
    if (proc.status !== 0) {
      const stderrText = typeof proc.stderr === "string" ? proc.stderr.trim() : "";
      const stdoutText = typeof proc.stdout === "string" ? proc.stdout.trim() : "";
      const detail = (stderrText || stdoutText).split(/\r?\n/).slice(0, 5).join(" | ");
      const exitLabel = proc.status !== null ? `exit ${proc.status}` : `signal ${proc.signal}`;
      throw new Error(
        `Test command failed (${exitLabel}): "${command}"${detail ? `\n  - ${detail}` : ""}`,
      );
    }
  }
}

function main(argv: string[]): number {
  try {
    const parsed = parseArgs({
      args: argv,
      allowPositionals: true,
      options: {
        test: { type: "string", multiple: true },
        tested: { type: "string" },
        gaps: { type: "string" },
        changed: { type: "string", multiple: true },
        "skip-test-exec": { type: "boolean", default: false },
      },
    });
    if (parsed.positionals.length !== 1) {
      throw new Error(
        "Usage: node verify_build_design.mjs <build_design_path> --test <cmd> --tested <N> --gaps <M> [--changed <path>] [--skip-test-exec]",
      );
    }

    const result = verifyBuildDesign({
      buildDesignPath: parsed.positionals[0],
      testCommands: parsed.values.test ?? [],
      tested: parseNonNegativeInt(parsed.values.tested, "--tested"),
      gaps: parseNonNegativeInt(parsed.values.gaps, "--gaps"),
      changedFiles: parsed.values.changed,
      skipTestExec: parsed.values["skip-test-exec"],
    });
    process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
    return 0;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`[cw-build:verify] FAILED ${message}\n`);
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
