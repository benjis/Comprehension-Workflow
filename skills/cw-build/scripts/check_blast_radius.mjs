#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { loadStateForSlice, readGitInfo, readUtf8Strict, resolveSliceFile, verifyDesignIntegrity, } from "./state.mjs";
const BLAST_RADIUS_HEADING_RE = /^###\s+(?:Blast Radius|影响范围)(?:\s*[（(].*[)）])?\s*$/;
const GREENFIELD_ESCAPE_RE = /^(?:None|无)\s*[—–-]\s*\S+/;
const BACKTICK_SPAN_RE = /`([^`\r\n]+)`/g;
const CW_INTERNAL_PREFIX = ".cw/";
const KNOWN_ROOT_EXTENSIONLESS_FILES = new Set([
    "Dockerfile",
    "Makefile",
    "LICENSE",
    "Procfile",
    "Gemfile",
    "Rakefile",
    "Justfile",
    "Brewfile",
    "Vagrantfile",
    "CODEOWNERS",
    "README",
    "CHANGELOG",
    "NOTICE",
]);
// WHY: Exclude spec/ and specs/ directories so specification docs (e.g., specs/openapi.yaml) are never downgraded to soft test warnings.
const TEST_DIRECTORY_SEGMENT_RE = /(?:^|\/)(?:test|tests|__tests__)\//i;
const TEST_FILENAME_PATTERNS = [
    /\.(?:test|spec)\.[^./]+$/i,
    /(?:_test|_spec)\.[^./]+$/i,
    /^test_[^/]+\.[^./]+$/i,
];
export function isTestFilePath(filePath) {
    let normalizedPath = filePath.replace(/\\/g, "/");
    if (normalizedPath.startsWith("./")) {
        normalizedPath = normalizedPath.slice(2);
    }
    if (TEST_DIRECTORY_SEGMENT_RE.test(normalizedPath)) {
        return true;
    }
    const lastSlashIndex = normalizedPath.lastIndexOf("/");
    let fileName = normalizedPath;
    if (lastSlashIndex >= 0) {
        fileName = normalizedPath.slice(lastSlashIndex + 1);
    }
    for (const pattern of TEST_FILENAME_PATTERNS) {
        if (pattern.test(fileName)) {
            return true;
        }
    }
    return false;
}
export function checkBlastRadius(options) {
    const resolved = resolveSliceFile(options.draftPath, "design.md");
    const { slice } = loadStateForSlice(resolved.statePath, resolved.sliceId);
    verifyDesignIntegrity(resolved, slice);
    const git = readGitInfo(resolved.projectRoot);
    const existingBuild = slice.build ?? {};
    const hasBaseCommit = typeof existingBuild.base_commit === "string" && existingBuild.base_commit.length > 0;
    const baseCommit = hasBaseCommit ? existingBuild.base_commit : git.head;
    const { text } = readUtf8Strict(resolved.realPath, resolved.relativePath);
    const parsed = parseBlastRadiusSection(text);
    const diffChanges = readGitNameStatus(resolved.projectRoot, baseCommit, git.head);
    const outOfBounds = [];
    const testOutOfBounds = [];
    if (!parsed.isGreenfield) {
        const allChangedPaths = collectUniqueSortedPaths([
            ...diffChanges.modified,
            ...diffChanges.added,
            ...diffChanges.deleted,
        ]);
        for (const filePath of allChangedPaths) {
            const isCovered = isPathCoveredByBlastRadius(filePath, parsed.declared);
            if (isCovered) {
                continue;
            }
            if (isTestFilePath(filePath)) {
                testOutOfBounds.push(filePath);
            }
            else {
                outOfBounds.push(filePath);
            }
        }
    }
    return {
        is_greenfield: parsed.isGreenfield,
        declared: parsed.declared,
        modified: diffChanges.modified,
        added: diffChanges.added,
        deleted: diffChanges.deleted,
        out_of_bounds: outOfBounds,
        test_out_of_bounds: testOutOfBounds,
    };
}
export function parseBlastRadiusSection(designMarkdown) {
    const lines = designMarkdown.split(/\r?\n/);
    const sectionLines = extractBlastRadiusLines(lines);
    const declared = [];
    const seen = new Set();
    let isGreenfield = false;
    for (const rawLine of sectionLines) {
        const trimmed = rawLine.trim();
        if (trimmed.length === 0 || trimmed.startsWith(">")) {
            continue;
        }
        if (GREENFIELD_ESCAPE_RE.test(trimmed)) {
            isGreenfield = true;
            continue;
        }
        const extractedPaths = extractPathsFromLine(trimmed);
        for (const candidate of extractedPaths) {
            if (!seen.has(candidate)) {
                seen.add(candidate);
                declared.push(candidate);
            }
        }
    }
    if (declared.length > 0) {
        isGreenfield = false;
    }
    return { isGreenfield, declared };
}
function extractBlastRadiusLines(lines) {
    const collected = [];
    let fenceMarker = null;
    let isInsideBlastRadius = false;
    for (const line of lines) {
        if (fenceMarker !== null) {
            const closeRe = new RegExp(`^\\s*${fenceMarker}{3,}\\s*$`);
            if (closeRe.test(line)) {
                fenceMarker = null;
            }
            continue;
        }
        const fenceMatch = /^\s*(`{3,}|~{3,})/.exec(line);
        if (fenceMatch !== null) {
            fenceMarker = fenceMatch[1][0];
            continue;
        }
        if (!isInsideBlastRadius) {
            if (BLAST_RADIUS_HEADING_RE.test(line.trim())) {
                isInsideBlastRadius = true;
            }
            continue;
        }
        const trimmed = line.trim();
        if (/^#{2,3}\s+/.test(trimmed) || trimmed.startsWith("<details")) {
            break;
        }
        collected.push(line);
    }
    return collected;
}
function extractPathsFromLine(line) {
    const results = [];
    const matches = line.matchAll(BACKTICK_SPAN_RE);
    for (const match of matches) {
        const rawValue = match[1].trim();
        const normalized = normalizeDeclaredPath(rawValue);
        if (normalized !== null) {
            results.push(normalized);
        }
    }
    return results;
}
function normalizeDeclaredPath(rawValue) {
    if (rawValue.length === 0 || /\s/.test(rawValue)) {
        return null;
    }
    const hasPathSeparator = rawValue.includes("/");
    const hasFileExtension = /\.[A-Za-z0-9]+$/.test(rawValue);
    const isKnownRootFile = KNOWN_ROOT_EXTENSIONLESS_FILES.has(rawValue);
    if (!hasPathSeparator && !hasFileExtension && !isKnownRootFile) {
        return null;
    }
    let cleaned = rawValue.replace(/\\/g, "/");
    if (cleaned.startsWith("./")) {
        cleaned = cleaned.slice(2);
    }
    return cleaned;
}
function readGitNameStatus(projectRoot, baseCommit, headCommit) {
    if (baseCommit === headCommit) {
        return { modified: [], added: [], deleted: [] };
    }
    const rawOutput = execFileSync("git", ["-C", projectRoot, "diff", "--name-status", `${baseCommit}..${headCommit}`], {
        encoding: "utf8",
        stdio: ["ignore", "pipe", "pipe"],
    });
    const modified = [];
    const added = [];
    const deleted = [];
    for (const rawLine of rawOutput.split(/\r?\n/)) {
        const trimmed = rawLine.trim();
        if (trimmed.length === 0) {
            continue;
        }
        const parts = trimmed.split("\t");
        const statusCode = parts[0];
        if (statusCode.startsWith("R") && parts.length >= 3) {
            const oldPath = parts[1];
            const newPath = parts[2];
            if (!isCwInternalPath(oldPath)) {
                deleted.push(oldPath);
            }
            if (!isCwInternalPath(newPath)) {
                added.push(newPath);
            }
            continue;
        }
        const targetPath = parts[1];
        if (!targetPath || isCwInternalPath(targetPath)) {
            continue;
        }
        if (statusCode === "A") {
            added.push(targetPath);
        }
        else if (statusCode === "D") {
            deleted.push(targetPath);
        }
        else {
            modified.push(targetPath);
        }
    }
    return {
        modified: collectUniqueSortedPaths(modified),
        added: collectUniqueSortedPaths(added),
        deleted: collectUniqueSortedPaths(deleted),
    };
}
function isCwInternalPath(filePath) {
    return filePath === ".cw" || filePath.startsWith(CW_INTERNAL_PREFIX);
}
function collectUniqueSortedPaths(paths) {
    return Array.from(new Set(paths)).sort();
}
function isPathCoveredByBlastRadius(filePath, declaredEntries) {
    for (const pattern of declaredEntries) {
        if (matchesDeclaredPattern(filePath, pattern)) {
            return true;
        }
    }
    return false;
}
function matchesDeclaredPattern(filePath, pattern) {
    if (filePath === pattern) {
        return true;
    }
    if (pattern.endsWith("/")) {
        return filePath.startsWith(pattern);
    }
    if (pattern.includes("*")) {
        const regex = globToRegExp(pattern);
        return regex.test(filePath);
    }
    return false;
}
function globToRegExp(globPattern) {
    let regexSource = "^";
    let index = 0;
    while (index < globPattern.length) {
        const currentChar = globPattern[index];
        const nextChar = globPattern[index + 1];
        if (currentChar === "*" && nextChar === "*") {
            regexSource += ".*";
            index += 2;
            continue;
        }
        if (currentChar === "*") {
            regexSource += "[^/]*";
            index += 1;
            continue;
        }
        if (/[.+?^${}()|[\]\\]/.test(currentChar)) {
            regexSource += `\\${currentChar}`;
        }
        else {
            regexSource += currentChar;
        }
        index += 1;
    }
    regexSource += "$";
    return new RegExp(regexSource);
}
function main(argv) {
    try {
        const parsed = parseArgs({
            args: argv,
            allowPositionals: true,
            options: {},
        });
        if (parsed.positionals.length !== 1) {
            throw new Error("Usage: node check_blast_radius.mjs <draft_path>");
        }
        const report = checkBlastRadius({ draftPath: parsed.positionals[0] });
        process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
        const hasProductionOutOfBounds = report.out_of_bounds.length > 0;
        const hasTestOutOfBounds = report.test_out_of_bounds.length > 0;
        if (hasProductionOutOfBounds) {
            const count = report.out_of_bounds.length;
            let noun = "files";
            if (count === 1) {
                noun = "file";
            }
            const fileLines = report.out_of_bounds.map((filePath) => `  - ${filePath}`).join("\n");
            process.stderr.write(`[cw-build:blast-radius] OUT OF BOUNDS (${count} ${noun}):\n${fileLines}\nRevert unrelated edits or justify each file in Structural Delta.\n`);
        }
        if (hasTestOutOfBounds) {
            const testCount = report.test_out_of_bounds.length;
            let testNoun = "files";
            if (testCount === 1) {
                testNoun = "file";
            }
            const testFileLines = report.test_out_of_bounds
                .map((filePath) => `  - ${filePath}`)
                .join("\n");
            process.stderr.write(`[cw-build:blast-radius] TEST OUT OF BOUNDS (soft warning, ${testCount} ${testNoun}):\n${testFileLines}\nPass to Independent Verifier for semantic triage (Benign vs Needs Attention).\n`);
        }
        if (hasProductionOutOfBounds) {
            return 1;
        }
        return 0;
    }
    catch (error) {
        const message = error instanceof Error ? error.message : String(error);
        process.stderr.write(`[cw-build:blast-radius] FAILED:\n  - ${message}\n`);
        return 1;
    }
}
function isMainModule() {
    if (!process.argv[1])
        return false;
    const selfPath = fileURLToPath(import.meta.url);
    try {
        return fs.realpathSync(path.resolve(process.argv[1])) === fs.realpathSync(selfPath);
    }
    catch {
        return path.resolve(process.argv[1]) === path.resolve(selfPath);
    }
}
if (isMainModule()) {
    process.exitCode = main(process.argv.slice(2));
}
