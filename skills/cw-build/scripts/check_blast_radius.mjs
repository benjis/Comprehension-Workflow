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
const LOCKED_CONFIG_BASENAMES = new Set([
    // JS / TS
    "package.json",
    "biome.json",
    "biome.jsonc",
    "tsconfig.json",
    // Ruby
    "Gemfile",
    "Gemfile.lock",
    ".rubocop.yml",
    ".rspec",
    // Python
    "pyproject.toml",
    "pytest.ini",
    "setup.cfg",
    "mypy.ini",
    "ruff.toml",
    ".flake8",
    // Go
    "go.mod",
    "go.sum",
    ".golangci.yml",
    ".golangci.yaml",
    // Rust
    "Cargo.toml",
    "Cargo.lock",
    "clippy.toml",
    "rustfmt.toml",
]);
const LOCKED_CONFIG_FILENAME_PATTERNS = [
    /^tsconfig\..+\.json$/i,
    /^vitest\.config\.[^/]+$/i,
    /^jest\.config\.[^/]+$/i,
    /^eslint\.config\.[^/]+$/i,
    /^\.eslintrc(?:\.[^/]+)?$/i,
];
const TS_JS_EXTENSIONS = new Set([".ts", ".tsx", ".mts", ".cts", ".js", ".jsx", ".mjs", ".cjs"]);
const TS_JS_CODE_RULES = [
    { label: "as unknown as", pattern: /\bas\s+unknown\s+as\b/ },
    { label: "as any", pattern: /\bas\s+any\b/ },
];
const TS_JS_COMMENT_RULES = [
    { label: "@ts-ignore", pattern: /@ts-ignore\b/ },
    { label: "@ts-expect-error", pattern: /@ts-expect-error\b/ },
    { label: "@ts-nocheck", pattern: /@ts-nocheck\b/ },
    { label: "biome-ignore", pattern: /biome-ignore\b/ },
    { label: "eslint-disable", pattern: /eslint-disable\b/ },
];
const RUBY_CODE_RULES = [{ label: "T.unsafe", pattern: /\bT\.unsafe\b/ }];
const RUBY_COMMENT_RULES = [
    { label: "rubocop:disable", pattern: /\brubocop:disable\b/ },
];
const PYTHON_CODE_RULES = [{ label: "cast(Any", pattern: /\bcast\s*\(\s*Any\b/ }];
const PYTHON_COMMENT_RULES = [
    { label: "# type: ignore", pattern: /#\s*type:\s*ignore\b/ },
    { label: "# noqa", pattern: /#\s*noqa\b/ },
];
const GO_COMMENT_RULES = [{ label: "//nolint", pattern: /\/\/\s*nolint\b/ }];
const RUST_CODE_RULES = [{ label: "#[allow(", pattern: /#\[\s*allow\s*\(/ }];
export function isLockedConfigFile(filePath) {
    let normalizedPath = filePath.replace(/\\/g, "/");
    if (normalizedPath.startsWith("./")) {
        normalizedPath = normalizedPath.slice(2);
    }
    const lastSlashIndex = normalizedPath.lastIndexOf("/");
    const fileName = lastSlashIndex >= 0 ? normalizedPath.slice(lastSlashIndex + 1) : normalizedPath;
    if (LOCKED_CONFIG_BASENAMES.has(fileName)) {
        return true;
    }
    return LOCKED_CONFIG_FILENAME_PATTERNS.some((pattern) => pattern.test(fileName));
}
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
    const customLockedPaths = loadCustomLockedPaths(resolved.projectRoot);
    const existingChanged = new Set([...diffChanges.modified, ...diffChanges.deleted]);
    const outOfBounds = [];
    const testOutOfBounds = [];
    const lockedViolations = [];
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
        const isExistingModifiedOrDeleted = existingChanged.has(filePath);
        const isCustomLocked = isPathCoveredByBlastRadius(filePath, customLockedPaths);
        const isLockedConfig = isLockedConfigFile(filePath);
        const isTestFile = isTestFilePath(filePath);
        if (isCustomLocked || (isExistingModifiedOrDeleted && (isLockedConfig || isTestFile))) {
            lockedViolations.push(filePath);
            if (!isTestFile) {
                outOfBounds.push(filePath);
            }
            continue;
        }
        if (parsed.isGreenfield) {
            if (isExistingModifiedOrDeleted) {
                outOfBounds.push(filePath);
            }
            continue;
        }
        if (isTestFile) {
            testOutOfBounds.push(filePath);
        }
        else {
            outOfBounds.push(filePath);
        }
    }
    const typeEscapeViolations = scanDiffForTypeEscapes(resolved.projectRoot, baseCommit, git.head);
    return {
        is_greenfield: parsed.isGreenfield,
        declared: parsed.declared,
        modified: diffChanges.modified,
        added: diffChanges.added,
        deleted: diffChanges.deleted,
        out_of_bounds: outOfBounds,
        test_out_of_bounds: testOutOfBounds,
        locked_violations: lockedViolations,
        type_escape_violations: typeEscapeViolations,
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
export function detectLineEscapes(filePath, lineText) {
    const ext = path.extname(filePath).toLowerCase();
    if (TS_JS_EXTENSIONS.has(ext)) {
        const { code, comment } = splitSlashStyleCodeAndComment(lineText);
        const hits = [];
        for (const rule of TS_JS_CODE_RULES) {
            if (rule.pattern.test(code)) {
                hits.push(rule.label);
                break;
            }
        }
        for (const rule of TS_JS_COMMENT_RULES) {
            if (rule.pattern.test(comment)) {
                hits.push(rule.label);
            }
        }
        return hits;
    }
    if (ext === ".rb") {
        const { code, comment } = splitHashStyleCodeAndComment(lineText);
        return collectRuleHits(code, RUBY_CODE_RULES, comment, RUBY_COMMENT_RULES);
    }
    if (ext === ".py" || ext === ".pyi") {
        const { code, comment } = splitHashStyleCodeAndComment(lineText);
        return collectRuleHits(code, PYTHON_CODE_RULES, comment, PYTHON_COMMENT_RULES);
    }
    if (ext === ".go") {
        const { comment } = splitSlashStyleCodeAndComment(lineText);
        return collectRuleHits("", [], comment, GO_COMMENT_RULES);
    }
    if (ext === ".rs") {
        const { code } = splitSlashStyleCodeAndComment(lineText);
        return collectRuleHits(code, RUST_CODE_RULES, "", []);
    }
    return [];
}
function collectRuleHits(code, codeRules, comment, commentRules) {
    const hits = [];
    for (const rule of codeRules) {
        if (rule.pattern.test(code)) {
            hits.push(rule.label);
        }
    }
    for (const rule of commentRules) {
        if (rule.pattern.test(comment)) {
            hits.push(rule.label);
        }
    }
    return hits;
}
// WHY: Strip string literals and regex literals before checking code tokens, and only inspect actual comments for directive tags, preventing self-hosting false positives on rule definitions or test fixtures.
function splitSlashStyleCodeAndComment(line) {
    let code = "";
    let comment = "";
    let quote = null;
    let inBlockComment = false;
    let inRegex = false;
    let inRegexCharClass = false;
    let lastSignificantChar = "";
    for (let i = 0; i < line.length; i += 1) {
        const ch = line[i];
        const next = line[i + 1] ?? "";
        if (inBlockComment) {
            comment += ch;
            if (ch === "*" && next === "/") {
                comment += "/";
                i += 1;
                inBlockComment = false;
            }
            continue;
        }
        if (quote !== null) {
            if (ch === "\\" && i + 1 < line.length) {
                i += 1;
                continue;
            }
            if (ch === quote) {
                quote = null;
                code += " ";
            }
            continue;
        }
        if (inRegex) {
            if (ch === "\\" && i + 1 < line.length) {
                i += 1;
                continue;
            }
            if (ch === "[") {
                inRegexCharClass = true;
            }
            else if (ch === "]") {
                inRegexCharClass = false;
            }
            else if (ch === "/" && !inRegexCharClass) {
                inRegex = false;
                code += " ";
            }
            continue;
        }
        if (ch === "'" || ch === '"' || ch === "`") {
            quote = ch;
            lastSignificantChar = ch;
            continue;
        }
        if (ch === "/" && next === "/") {
            comment += line.slice(i);
            break;
        }
        if (ch === "/" && next === "*") {
            inBlockComment = true;
            comment += "/*";
            i += 1;
            continue;
        }
        if (ch === "/" && canStartRegexLiteral(lastSignificantChar)) {
            inRegex = true;
            inRegexCharClass = false;
            continue;
        }
        code += ch;
        if (!/\s/.test(ch)) {
            lastSignificantChar = ch;
        }
    }
    return { code, comment };
}
function canStartRegexLiteral(prevChar) {
    return prevChar === "" || "=(,:;[!&|?{}+-~^%<>".includes(prevChar);
}
function splitHashStyleCodeAndComment(line) {
    let code = "";
    let comment = "";
    let quote = null;
    for (let i = 0; i < line.length; i += 1) {
        const ch = line[i];
        if (quote !== null) {
            if (ch === "\\" && i + 1 < line.length) {
                i += 1;
                continue;
            }
            if (ch === quote) {
                quote = null;
                code += " ";
            }
            continue;
        }
        if (ch === "'" || ch === '"') {
            quote = ch;
            continue;
        }
        if (ch === "#") {
            comment = line.slice(i);
            break;
        }
        code += ch;
    }
    return { code, comment };
}
export function scanDiffForTypeEscapes(projectRoot, baseCommit, headCommit) {
    if (baseCommit === headCommit) {
        return [];
    }
    const diffText = execFileSync("git", ["-C", projectRoot, "diff", "-U0", "--no-color", `${baseCommit}..${headCommit}`], {
        encoding: "utf8",
        stdio: ["ignore", "pipe", "pipe"],
    });
    const violations = [];
    let currentFile = null;
    let currentLine = 0;
    for (const rawLine of diffText.split(/\r?\n/)) {
        if (rawLine.startsWith("+++ b/")) {
            currentFile = rawLine.slice(6).trim();
            continue;
        }
        if (rawLine.startsWith("+++ /dev/null")) {
            currentFile = null;
            continue;
        }
        if (rawLine.startsWith("@@ ")) {
            const hunkMatch = /\+(\d+)(?:,\d+)?\s+@@/.exec(rawLine);
            if (hunkMatch) {
                currentLine = Number.parseInt(hunkMatch[1], 10);
            }
            continue;
        }
        if (currentFile === null || isCwInternalPath(currentFile)) {
            continue;
        }
        if (rawLine.startsWith("+") && !rawLine.startsWith("+++")) {
            const addedText = rawLine.slice(1);
            const rules = detectLineEscapes(currentFile, addedText);
            for (const rule of rules) {
                violations.push({
                    file: currentFile,
                    line: currentLine,
                    rule,
                    snippet: addedText.trim().slice(0, 120),
                });
            }
            currentLine += 1;
        }
    }
    return violations;
}
function loadCustomLockedPaths(projectRoot) {
    const configPath = path.join(projectRoot, ".cw", "config.yaml");
    if (!fs.existsSync(configPath)) {
        return [];
    }
    try {
        const content = new TextDecoder("utf-8", { fatal: true }).decode(fs.readFileSync(configPath));
        return parseLockedPathsYaml(content);
    }
    catch {
        return [];
    }
}
function parseLockedPathsYaml(content) {
    const paths = [];
    const stack = [];
    const lines = content.replace(/^\uFEFF/, "").split(/\r?\n/);
    let insideList = false;
    let listKeyIndent = 0;
    for (const rawLine of lines) {
        const trimmed = rawLine.trim();
        if (trimmed === "" || trimmed.startsWith("#")) {
            continue;
        }
        const indentMatch = /^(\s*)/.exec(rawLine);
        const indent = indentMatch ? indentMatch[1].replace(/\t/g, "  ").length : 0;
        if (insideList) {
            const itemMatch = /^-\s+(.*)$/.exec(trimmed);
            if (itemMatch && indent >= listKeyIndent) {
                const cleaned = cleanYamlScalar(itemMatch[1]);
                if (cleaned.length > 0) {
                    paths.push(cleaned);
                }
                continue;
            }
            if (trimmed === "-" && indent >= listKeyIndent) {
                continue;
            }
            insideList = false;
        }
        const kvMatch = /^([A-Za-z0-9_-]+)\s*:(.*)$/.exec(trimmed);
        if (!kvMatch) {
            continue;
        }
        const key = kvMatch[1];
        const rest = kvMatch[2].trim();
        while (stack.length > 0 && stack[stack.length - 1].indent >= indent) {
            stack.pop();
        }
        const fullPath = [...stack.map((entry) => entry.key), key].join(".");
        const cleanedRest = stripYamlComment(rest);
        if (fullPath === "build.locked_paths") {
            if (cleanedRest === "") {
                insideList = true;
                listKeyIndent = indent;
                stack.push({ indent, key });
                continue;
            }
            if (cleanedRest.startsWith("[") && cleanedRest.endsWith("]")) {
                const inner = cleanedRest.slice(1, -1).trim();
                if (inner.length === 0)
                    return [];
                return inner
                    .split(",")
                    .map((item) => cleanYamlScalar(item))
                    .filter((item) => item.length > 0);
            }
        }
        if (cleanedRest === "") {
            stack.push({ indent, key });
        }
    }
    return paths;
}
function stripYamlComment(raw) {
    let inSingle = false;
    let inDouble = false;
    for (let i = 0; i < raw.length; i += 1) {
        const ch = raw[i];
        if (ch === "'" && !inDouble)
            inSingle = !inSingle;
        else if (ch === '"' && !inSingle)
            inDouble = !inDouble;
        else if (ch === "#" && !inSingle && !inDouble && (i === 0 || /\s/.test(raw[i - 1]))) {
            return raw.slice(0, i).trim();
        }
    }
    return raw.trim();
}
function cleanYamlScalar(raw) {
    const cleaned = stripYamlComment(raw);
    if (cleaned.length >= 2 &&
        ((cleaned.startsWith('"') && cleaned.endsWith('"')) ||
            (cleaned.startsWith("'") && cleaned.endsWith("'")))) {
        return cleaned.slice(1, -1).trim();
    }
    return cleaned;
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
        const hasLockedViolations = report.locked_violations.length > 0;
        const hasTypeEscapes = report.type_escape_violations.length > 0;
        if (hasProductionOutOfBounds) {
            const count = report.out_of_bounds.length;
            let noun = "files";
            if (count === 1) {
                noun = "file";
            }
            const fileLines = report.out_of_bounds.map((filePath) => `  - ${filePath}`).join("\n");
            process.stderr.write(`[cw-build:blast-radius] OUT OF BOUNDS (${count} ${noun}):\n${fileLines}\nRevert unrelated edits or justify each file in Structural Delta.\n`);
        }
        if (hasLockedViolations) {
            const lockLines = report.locked_violations.map((filePath) => `  - ${filePath}`).join("\n");
            process.stderr.write(`[cw-build:blast-radius] LOCKED FILE VIOLATION (${report.locked_violations.length}):\n${lockLines}\nModifying existing test or config files requires explicit declaration in design.md Blast Radius.\n`);
        }
        if (hasTypeEscapes) {
            const escapeLines = report.type_escape_violations
                .map((v) => `  - ${v.file}:${v.line} [${v.rule}]: ${v.snippet}`)
                .join("\n");
            process.stderr.write(`[cw-build:blast-radius] TYPE/LINTER ESCAPE DETECTED (${report.type_escape_violations.length}):\n${escapeLines}\nRemove type/linter bypasses from added diff lines.\n`);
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
        if (hasProductionOutOfBounds || hasLockedViolations || hasTypeEscapes) {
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
