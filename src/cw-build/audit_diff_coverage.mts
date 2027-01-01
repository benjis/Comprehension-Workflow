#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { isTestFilePath } from "./check_blast_radius.mjs";
import {
  loadStateForSlice,
  readGitInfo,
  resolveSliceFile,
  verifyDesignIntegrity,
} from "./state.mjs";

export interface DiffCoverageFinding {
  file: string;
  line: number;
  snippet: string;
  reason: string;
}

export interface DiffCoverageReport {
  ok: boolean;
  status: "audited" | "skipped";
  message?: string;
  format: "lcov" | "json" | null;
  coverage_path: string | null;
  diff_files_checked: number;
  requirement_gaps: DiffCoverageFinding[];
  exempt_defensive: DiffCoverageFinding[];
  suspected_scope_creep: DiffCoverageFinding[];
}

export interface AuditDiffCoverageOptions {
  draftPath: string;
  lcovPath?: string;
  coverageJsonPath?: string;
  tracePath?: string;
}

interface TraceCodeOwnership {
  hasTrace: boolean;
  linkedFiles: Set<string>;
  linkedRanges: Map<string, Array<{ start: number; end: number }>>;
}

const DEFENSIVE_EXEMPTION_RE =
  /\bassertNever\b|c8\s+ignore|v8\s+ignore|istanbul\s+ignore|\bnocov\b|pragma:\s*no\s+cover|\bunreachable!\s*\(/i;
const DEFAULT_LCOV_CANDIDATES = ["coverage/lcov.info", "lcov.info"];
const DEFAULT_JSON_CANDIDATES = ["coverage/coverage-final.json"];

export function normalizeCoveragePath(rawPath: string, projectRoot: string): string {
  const trimmed = rawPath.trim().replace(/\\/g, "/");
  if (trimmed.length === 0) {
    return "";
  }

  const normalizedRoot = projectRoot.replace(/\\/g, "/").replace(/\/+$/, "");
  let realRoot = normalizedRoot;
  try {
    realRoot = fs.realpathSync(projectRoot).replace(/\\/g, "/").replace(/\/+$/, "");
  } catch {
    // Keep normalizedRoot fallback
  }

  let candidate = trimmed;
  if (path.isAbsolute(rawPath) || /^[A-Za-z]:\//.test(trimmed)) {
    if (candidate.startsWith(`${normalizedRoot}/`)) {
      candidate = candidate.slice(normalizedRoot.length + 1);
    } else if (candidate.startsWith(`${realRoot}/`)) {
      candidate = candidate.slice(realRoot.length + 1);
    } else {
      const rel = path.relative(projectRoot, rawPath).replace(/\\/g, "/");
      if (!rel.startsWith("..") && !path.isAbsolute(rel)) {
        candidate = rel;
      }
    }
  }

  while (candidate.startsWith("./")) {
    candidate = candidate.slice(2);
  }
  return candidate;
}

export function parseLcovUncovered(
  lcovText: string,
  projectRoot: string,
): Map<string, Set<number>> {
  const uncoveredByFile = new Map<string, Set<number>>();
  let currentFile: string | null = null;
  let branchUncovered = new Set<number>();
  let lineUncovered = new Set<number>();
  let sawBranchRecord = false;

  const flushRecord = (): void => {
    if (currentFile === null) {
      return;
    }
    const chosen = sawBranchRecord ? branchUncovered : lineUncovered;
    if (chosen.size > 0) {
      const existing = uncoveredByFile.get(currentFile) ?? new Set<number>();
      for (const line of chosen) {
        existing.add(line);
      }
      uncoveredByFile.set(currentFile, existing);
    }
    currentFile = null;
    branchUncovered = new Set<number>();
    lineUncovered = new Set<number>();
    sawBranchRecord = false;
  };

  for (const rawLine of lcovText.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (line.startsWith("SF:")) {
      flushRecord();
      const normalized = normalizeCoveragePath(line.slice(3), projectRoot);
      currentFile = normalized.length > 0 ? normalized : null;
      continue;
    }
    if (line === "end_of_record") {
      flushRecord();
      continue;
    }
    if (currentFile === null) {
      continue;
    }
    if (line.startsWith("BRDA:")) {
      sawBranchRecord = true;
      const parts = line.slice(5).split(",");
      if (parts.length >= 4) {
        const lineNo = Number.parseInt(parts[0], 10);
        const taken = parts[3].trim();
        if (Number.isInteger(lineNo) && lineNo > 0 && (taken === "0" || taken === "-")) {
          branchUncovered.add(lineNo);
        }
      }
      continue;
    }
    if (line.startsWith("DA:")) {
      const parts = line.slice(3).split(",");
      if (parts.length >= 2) {
        const lineNo = Number.parseInt(parts[0], 10);
        const hits = Number.parseInt(parts[1], 10);
        if (Number.isInteger(lineNo) && lineNo > 0 && hits === 0) {
          lineUncovered.add(lineNo);
        }
      }
    }
  }
  flushRecord();
  return uncoveredByFile;
}

export function parseCoverageJsonUncovered(
  jsonText: string,
  projectRoot: string,
): Map<string, Set<number>> {
  const parsed = JSON.parse(jsonText) as Record<
    string,
    {
      path?: string;
      branchMap?: Record<
        string,
        {
          loc?: { start?: { line?: number } };
          locations?: Array<{ start?: { line?: number } }>;
        }
      >;
      b?: Record<string, number[]>;
      statementMap?: Record<string, { start?: { line?: number } }>;
      s?: Record<string, number>;
    }
  >;

  const uncoveredByFile = new Map<string, Set<number>>();
  for (const [rawKey, entry] of Object.entries(parsed)) {
    if (!entry || typeof entry !== "object") {
      continue;
    }
    const rawFile = typeof entry.path === "string" && entry.path.length > 0 ? entry.path : rawKey;
    const relPath = normalizeCoveragePath(rawFile, projectRoot);
    if (relPath.length === 0) {
      continue;
    }

    const uncoveredLines = new Set<number>();
    const branchEntries = entry.branchMap ? Object.entries(entry.branchMap) : [];
    if (branchEntries.length > 0 && entry.b) {
      for (const [branchId, meta] of branchEntries) {
        const counts = entry.b[branchId];
        if (!Array.isArray(counts)) {
          continue;
        }
        for (let idx = 0; idx < counts.length; idx += 1) {
          if (counts[idx] === 0) {
            const locLine = meta.locations?.[idx]?.start?.line ?? meta.loc?.start?.line;
            if (typeof locLine === "number" && locLine > 0) {
              uncoveredLines.add(locLine);
            }
          }
        }
      }
    } else if (entry.statementMap && entry.s) {
      for (const [stmtId, loc] of Object.entries(entry.statementMap)) {
        if (entry.s[stmtId] === 0 && typeof loc.start?.line === "number" && loc.start.line > 0) {
          uncoveredLines.add(loc.start.line);
        }
      }
    }

    if (uncoveredLines.size > 0) {
      uncoveredByFile.set(relPath, uncoveredLines);
    }
  }

  return uncoveredByFile;
}

export function extractDiffAddedLines(
  projectRoot: string,
  baseCommit: string,
  headCommit: string,
): Map<string, Set<number>> {
  const addedByFile = new Map<string, Set<number>>();
  if (baseCommit === headCommit) {
    return addedByFile;
  }

  const diffText = execFileSync(
    "git",
    ["-C", projectRoot, "diff", "-U0", "--no-color", `${baseCommit}..${headCommit}`],
    {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    },
  );

  let currentFile: string | null = null;
  let currentLine = 0;

  for (const rawLine of diffText.split(/\r?\n/)) {
    if (rawLine.startsWith("+++ b/")) {
      const candidate = rawLine.slice(6).trim();
      if (candidate.startsWith(".cw/") || candidate === ".cw" || isTestFilePath(candidate)) {
        currentFile = null;
      } else {
        currentFile = candidate;
      }
      continue;
    }
    if (rawLine.startsWith("+++ /dev/null")) {
      currentFile = null;
      continue;
    }
    if (rawLine.startsWith("@@ ")) {
      const match = /\+(\d+)(?:,\d+)?\s+@@/.exec(rawLine);
      if (match) {
        currentLine = Number.parseInt(match[1], 10);
      }
      continue;
    }
    if (currentFile === null) {
      continue;
    }
    if (rawLine.startsWith("+") && !rawLine.startsWith("+++")) {
      const set = addedByFile.get(currentFile) ?? new Set<number>();
      set.add(currentLine);
      addedByFile.set(currentFile, set);
      currentLine += 1;
    }
  }

  return addedByFile;
}

export function auditDiffCoverage(options: AuditDiffCoverageOptions): DiffCoverageReport {
  const resolved = resolveSliceFile(options.draftPath, "design.md");
  const { slice } = loadStateForSlice(resolved.statePath, resolved.sliceId);
  verifyDesignIntegrity(resolved, slice);

  const coverageSource = resolveCoverageSource(resolved.projectRoot, options);
  if (coverageSource === null) {
    return {
      ok: true,
      status: "skipped",
      message:
        "No coverage report found (checked --lcov / --coverage-json and default coverage/lcov.info, coverage/coverage-final.json). Skipping diff coverage triage.",
      format: null,
      coverage_path: null,
      diff_files_checked: 0,
      requirement_gaps: [],
      exempt_defensive: [],
      suspected_scope_creep: [],
    };
  }

  const git = readGitInfo(resolved.projectRoot);
  const existingBuild = slice.build ?? {};
  const baseCommit =
    typeof existingBuild.base_commit === "string" && existingBuild.base_commit.length > 0
      ? existingBuild.base_commit
      : git.head;

  const diffAddedByFile = extractDiffAddedLines(resolved.projectRoot, baseCommit, git.head);
  const rawCoverageText = fs.readFileSync(coverageSource.absPath, "utf8");
  const uncoveredByFile =
    coverageSource.format === "lcov"
      ? parseLcovUncovered(rawCoverageText, resolved.projectRoot)
      : parseCoverageJsonUncovered(rawCoverageText, resolved.projectRoot);

  const ownership = loadTraceOwnership(resolved.projectRoot, options.tracePath);
  const requirementGaps: DiffCoverageFinding[] = [];
  const exemptDefensive: DiffCoverageFinding[] = [];
  const suspectedScopeCreep: DiffCoverageFinding[] = [];

  for (const [relFile, addedLines] of diffAddedByFile.entries()) {
    const uncoveredLines = uncoveredByFile.get(relFile);
    if (!uncoveredLines || uncoveredLines.size === 0) {
      continue;
    }

    const sourceLines = readSourceLinesSafe(path.join(resolved.projectRoot, relFile));
    const sortedLines = Array.from(addedLines).sort((a, b) => a - b);

    for (const lineNo of sortedLines) {
      if (!uncoveredLines.has(lineNo)) {
        continue;
      }

      const currentText = sourceLines[lineNo - 1] ?? "";
      const prevText = lineNo >= 2 ? (sourceLines[lineNo - 2] ?? "") : "";
      const snippet = currentText.trim().slice(0, 120);

      if (DEFENSIVE_EXEMPTION_RE.test(currentText) || DEFENSIVE_EXEMPTION_RE.test(prevText)) {
        exemptDefensive.push({
          file: relFile,
          line: lineNo,
          snippet,
          reason: "Exempt defensive guard (explicit ignore / exhaustiveness check)",
        });
        continue;
      }

      if (!ownership.hasTrace || isLineOwnedByTrace(relFile, lineNo, ownership)) {
        requirementGaps.push({
          file: relFile,
          line: lineNo,
          snippet,
          reason: ownership.hasTrace
            ? "Uncovered diff branch in requirement-linked code"
            : "Uncovered diff branch (no trace graph supplied)",
        });
      } else {
        suspectedScopeCreep.push({
          file: relFile,
          line: lineNo,
          snippet,
          reason: "Uncovered diff branch not linked to any design/requirement node in trace",
        });
      }
    }
  }

  return {
    ok: requirementGaps.length === 0,
    status: "audited",
    format: coverageSource.format,
    coverage_path: normalizeCoveragePath(coverageSource.absPath, resolved.projectRoot),
    diff_files_checked: diffAddedByFile.size,
    requirement_gaps: requirementGaps,
    exempt_defensive: exemptDefensive,
    suspected_scope_creep: suspectedScopeCreep,
  };
}

function resolveCoverageSource(
  projectRoot: string,
  options: AuditDiffCoverageOptions,
): { format: "lcov" | "json"; absPath: string } | null {
  if (typeof options.lcovPath === "string" && options.lcovPath.trim().length > 0) {
    const abs = path.resolve(projectRoot, options.lcovPath.trim());
    return fs.existsSync(abs) ? { format: "lcov", absPath: abs } : null;
  }
  if (typeof options.coverageJsonPath === "string" && options.coverageJsonPath.trim().length > 0) {
    const abs = path.resolve(projectRoot, options.coverageJsonPath.trim());
    return fs.existsSync(abs) ? { format: "json", absPath: abs } : null;
  }

  for (const rel of DEFAULT_LCOV_CANDIDATES) {
    const abs = path.join(projectRoot, rel);
    if (fs.existsSync(abs)) {
      return { format: "lcov", absPath: abs };
    }
  }
  for (const rel of DEFAULT_JSON_CANDIDATES) {
    const abs = path.join(projectRoot, rel);
    if (fs.existsSync(abs)) {
      return { format: "json", absPath: abs };
    }
  }
  return null;
}

function loadTraceOwnership(projectRoot: string, tracePath?: string): TraceCodeOwnership {
  const empty: TraceCodeOwnership = {
    hasTrace: false,
    linkedFiles: new Set<string>(),
    linkedRanges: new Map<string, Array<{ start: number; end: number }>>(),
  };
  if (typeof tracePath !== "string" || tracePath.trim().length === 0) {
    return empty;
  }
  const absTrace = path.resolve(projectRoot, tracePath.trim());
  if (!fs.existsSync(absTrace)) {
    return empty;
  }

  let parsed: {
    nodes?: Array<{ id?: string; type?: string; anchor?: string; lines?: unknown }>;
    edges?: Array<{ from?: string; to?: string; relation?: string }>;
  };
  try {
    parsed = JSON.parse(fs.readFileSync(absTrace, "utf8"));
  } catch {
    return empty;
  }

  const linkedCodeIds = new Set<string>();
  for (const edge of parsed.edges ?? []) {
    if (edge.relation === "implemented_by" && typeof edge.to === "string") {
      linkedCodeIds.add(edge.to);
    }
  }

  const linkedFiles = new Set<string>();
  const linkedRanges = new Map<string, Array<{ start: number; end: number }>>();
  for (const node of parsed.nodes ?? []) {
    if (
      node.type !== "code" ||
      typeof node.id !== "string" ||
      !linkedCodeIds.has(node.id) ||
      typeof node.anchor !== "string"
    ) {
      continue;
    }
    const hashIdx = node.anchor.indexOf("#");
    if (hashIdx <= 0) {
      continue;
    }
    const relFile = normalizeCoveragePath(node.anchor.slice(0, hashIdx), projectRoot);
    linkedFiles.add(relFile);

    const parsedRange = parseOptionalLineRange(node.lines);
    if (parsedRange !== null) {
      const existing = linkedRanges.get(relFile) ?? [];
      existing.push(parsedRange);
      linkedRanges.set(relFile, existing);
    }
  }

  return { hasTrace: true, linkedFiles, linkedRanges };
}

function parseOptionalLineRange(raw: unknown): { start: number; end: number } | null {
  if (
    Array.isArray(raw) &&
    raw.length === 2 &&
    Number.isInteger(raw[0]) &&
    Number.isInteger(raw[1])
  ) {
    return { start: raw[0], end: raw[1] };
  }
  if (
    raw &&
    typeof raw === "object" &&
    Number.isInteger((raw as { start?: unknown }).start) &&
    Number.isInteger((raw as { end?: unknown }).end)
  ) {
    return {
      start: (raw as { start: number }).start,
      end: (raw as { end: number }).end,
    };
  }
  if (typeof raw === "string") {
    const match = /^(\d+)\s*[-–]\s*(\d+)$/.exec(raw.trim());
    if (match) {
      return {
        start: Number.parseInt(match[1], 10),
        end: Number.parseInt(match[2], 10),
      };
    }
  }
  return null;
}

function isLineOwnedByTrace(
  relFile: string,
  lineNo: number,
  ownership: TraceCodeOwnership,
): boolean {
  if (!ownership.linkedFiles.has(relFile)) {
    return false;
  }
  const ranges = ownership.linkedRanges.get(relFile);
  if (!ranges || ranges.length === 0) {
    return true;
  }
  return ranges.some((range) => lineNo >= range.start && lineNo <= range.end);
}

function readSourceLinesSafe(absPath: string): string[] {
  try {
    return fs.readFileSync(absPath, "utf8").split(/\r?\n/);
  } catch {
    return [];
  }
}

function main(argv: string[]): number {
  try {
    const parsed = parseArgs({
      args: argv,
      allowPositionals: true,
      options: {
        lcov: { type: "string" },
        "coverage-json": { type: "string" },
        trace: { type: "string" },
      },
    });
    if (parsed.positionals.length !== 1) {
      throw new Error(
        "Usage: node audit_diff_coverage.mjs <draft_path> [--lcov <path>] [--coverage-json <path>] [--trace <trace.build.tmp.json>]",
      );
    }

    const report = auditDiffCoverage({
      draftPath: parsed.positionals[0],
      lcovPath: parsed.values.lcov,
      coverageJsonPath: parsed.values["coverage-json"],
      tracePath: parsed.values.trace,
    });
    process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);

    if (report.status === "skipped") {
      process.stderr.write(`[cw-build:diff-coverage] SKIPPED: ${report.message}\n`);
      return 0;
    }

    if (report.requirement_gaps.length > 0) {
      const lines = report.requirement_gaps
        .map((item) => `  - ${item.file}:${item.line} — ${item.snippet}`)
        .join("\n");
      process.stderr.write(
        `[cw-build:diff-coverage] REQUIREMENT COVERAGE GAPS (${report.requirement_gaps.length}):\n${lines}\n`,
      );
    }
    if (report.suspected_scope_creep.length > 0) {
      const lines = report.suspected_scope_creep
        .map((item) => `  - ${item.file}:${item.line} — ${item.snippet}`)
        .join("\n");
      process.stderr.write(
        `[cw-build:diff-coverage] SUSPECTED SCOPE CREEP (${report.suspected_scope_creep.length}, pass to Verifier):\n${lines}\n`,
      );
    }

    return report.ok ? 0 : 1;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`[cw-build:diff-coverage] FAILED:\n  - ${message}\n`);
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
