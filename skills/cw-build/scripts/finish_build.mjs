#!/usr/bin/env node
import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { assertCleanWorkspaceOutsideCw, assertNoGitOperationInProgress, loadStateForSlice, readGitInfo, readUtf8Strict, resolveSliceFile, verifyDesignIntegrity, writeFileAtomically, writeStateAtomically, } from "./state.mjs";
import { validateBuildDesignMarkdown } from "./verify_build_design.mjs";
const DEFAULT_HOOK_TIMEOUT_MS = 60_000;
const MAX_HOOK_ERROR_LENGTH = 300;
const NEEDS_ATTENTION_HEADING_RE = /^##\s+(?:Needs Attention|需人工关注)(?:\s*[（(].*[)）])?\s*$/;
const ZERO_ATTENTION_RE = /^0\s*(?:items?\s+need\s+attention|项需人工关注)(?:\b|[—–\-\s，,。.!！]|$)/i;
const NON_ZERO_ATTENTION_RE = /[1-9]\d*\s*(?:items?\s+need\s+attention|项需人工关注)/i;
const BENIGN_SUMMARY_RE = /\bBenign\b|良性|确定性审计软信号|soft\s+signal|0\s*项|0\s*items?/i;
const BENIGN_TAG_RE = /\bBenign\b|良性/i;
export function finishBuild(options) {
    const resolved = resolveSliceFile(options.buildDesignPath, "build-design.md");
    const { state, slice } = loadStateForSlice(resolved.statePath, resolved.sliceId);
    if (slice.status !== "verified" && slice.status !== "completed") {
        throw new Error(`Slice "${resolved.sliceId}" has status "${slice.status}" (expected "verified").\n  - Run Independent Verification and verify_build_design.mjs before finishing.`);
    }
    verifyDesignIntegrity(resolved, slice);
    assertNoGitOperationInProgress(resolved.projectRoot);
    const git = readGitInfo(resolved.projectRoot);
    assertCleanWorkspaceOutsideCw(resolved.projectRoot);
    const verifiedCommit = slice.build?.source_commit;
    assertHeadMatchesVerifiedCommit(resolved.projectRoot, resolved.sliceId, slice.status, verifiedCommit, git.head);
    assertValidTestCommands(resolved.sliceId, slice.build?.test_commands);
    const expectedCommit = verifiedCommit;
    const { text } = readUtf8Strict(resolved.realPath, resolved.relativePath);
    const validation = validateBuildDesignMarkdown(text, {
        expectedRevision: slice.design.revision,
        expectedCommit,
    });
    if (!validation.ok) {
        const firstIssue = validation.issues[0];
        throw new Error(`build-design.md validation failed (${validation.issues.length} issue(s)) — e.g., Line ${firstIssue.line}: ${firstIssue.message}\n  - Fix ${resolved.relativePath} and re-run verify_build_design.mjs.`);
    }
    const isHeadless = options.headless === true || isHeadlessEnvEnabled(process.env.CW_HEADLESS);
    if (isHeadless) {
        const coverageGaps = slice.build?.coverage?.gaps;
        if (typeof coverageGaps !== "number" || coverageGaps !== 0) {
            const gapLabel = typeof coverageGaps === "number" ? String(coverageGaps) : "missing";
            throw new Error(`Headless auto-finish blocked for slice "${resolved.sliceId}": coverage.gaps is ${gapLabel} (expected 0). Keep status "${slice.status}" and escalate to human decision.`);
        }
        const attention = inspectNeedsAttentionSection(text);
        if (!attention.isZero) {
            throw new Error(`Headless auto-finish blocked for slice "${resolved.sliceId}": Needs Attention is not zero. Keep status "${slice.status}" and escalate to human decision:\n    - ${attention.summary}`);
        }
    }
    const existingCompletedAt = slice.build?.completed_at;
    let completedAt = new Date().toISOString();
    if (slice.status === "completed" && typeof existingCompletedAt === "string") {
        completedAt = existingCompletedAt;
    }
    slice.status = "completed";
    slice.build = {
        ...(slice.build ?? {}),
        completed_at: completedAt,
    };
    state.active_slice = resolved.sliceId;
    state.slices[resolved.sliceId] = slice;
    writeStateAtomically(resolved.statePath, state);
    const result = {
        slice_id: resolved.sliceId,
        status: "completed",
        completed_at: completedAt,
        post_finish_hooks: [],
    };
    if (options.exportDoc === true) {
        const exportRelativePath = `docs/designs/${resolved.sliceId}.md`;
        const exportAbsolutePath = path.join(resolved.projectRoot, exportRelativePath);
        writeFileAtomically(exportAbsolutePath, text);
        result.exported_doc = exportRelativePath;
    }
    let hooks = [];
    try {
        hooks = loadPostFinishHooks(resolved.projectRoot);
    }
    catch (error) {
        const warningDetail = error instanceof Error ? error.message : String(error);
        process.stderr.write(`[cw-build:finish] WARNING: failed to read .cw/config.yaml post_finish.hooks — ${warningDetail}\n`);
        result.post_finish_warning = warningDetail;
        return result;
    }
    if (hooks.length === 0) {
        return result;
    }
    let hookTimeoutMs = DEFAULT_HOOK_TIMEOUT_MS;
    if (typeof options.hookTimeoutMs === "number" && options.hookTimeoutMs > 0) {
        hookTimeoutMs = options.hookTimeoutMs;
    }
    const hookEnvironment = {
        ...process.env,
        CW_SLICE_ID: resolved.sliceId,
        CW_PROJECT_ROOT: resolved.projectRoot,
        CW_SOURCE_COMMIT: expectedCommit,
        CW_BUILD_DESIGN_PATH: resolved.relativePath,
    };
    result.post_finish_hooks = runPostFinishHooks(hooks, resolved.projectRoot, hookEnvironment, hookTimeoutMs);
    return result;
}
export function inspectNeedsAttentionSection(buildDesignMarkdown) {
    const lines = buildDesignMarkdown.split(/\r?\n/);
    const contentLines = [];
    let fenceMarker = null;
    let insideSection = false;
    for (const rawLine of lines) {
        if (fenceMarker !== null) {
            const closeRe = new RegExp(`^\\s*${fenceMarker}{3,}\\s*$`);
            if (closeRe.test(rawLine)) {
                fenceMarker = null;
            }
            continue;
        }
        const fenceMatch = /^\s*(`{3,}|~{3,})/.exec(rawLine);
        if (fenceMatch !== null) {
            fenceMarker = fenceMatch[1][0];
            continue;
        }
        const trimmed = rawLine.trim();
        if (!insideSection) {
            if (NEEDS_ATTENTION_HEADING_RE.test(trimmed)) {
                insideSection = true;
            }
            continue;
        }
        if (/^##\s+/.test(trimmed)) {
            break;
        }
        if (trimmed.length === 0 || trimmed.startsWith(">")) {
            continue;
        }
        contentLines.push(trimmed);
    }
    if (contentLines.length === 0) {
        return {
            isZero: false,
            summary: "Missing or empty Needs Attention section.",
        };
    }
    const firstLine = contentLines[0];
    const normalizedFirstLine = firstLine
        .replace(/^[-*+]\s+/, "")
        .replace(/^(?:✅|🟢)\s*/u, "")
        .replace(/\*{1,2}/g, "")
        .trim();
    if (!ZERO_ATTENTION_RE.test(normalizedFirstLine)) {
        return {
            isZero: false,
            summary: contentLines.slice(0, 3).join(" | "),
        };
    }
    for (let index = 1; index < contentLines.length; index += 1) {
        const line = contentLines[index];
        if (/(?:⚠️|🔴|❌)/u.test(line) || NON_ZERO_ATTENTION_RE.test(line)) {
            return { isZero: false, summary: line };
        }
        if (/^\|.+\|$/.test(line)) {
            if (/^\|[\s|:-]+\|$/.test(line)) {
                continue;
            }
            const nextLine = contentLines[index + 1];
            if (typeof nextLine === "string" && /^\|[\s|:-]+\|$/.test(nextLine)) {
                continue;
            }
            if (!BENIGN_TAG_RE.test(line)) {
                return { isZero: false, summary: line };
            }
            continue;
        }
        if (!BENIGN_SUMMARY_RE.test(line)) {
            return { isZero: false, summary: line };
        }
    }
    return { isZero: true, summary: firstLine };
}
function isHeadlessEnvEnabled(value) {
    if (typeof value !== "string") {
        return false;
    }
    const normalized = value.trim().toLowerCase();
    return normalized === "1" || normalized === "true";
}
export function loadPostFinishHooks(projectRoot) {
    const configPath = path.join(projectRoot, ".cw", "config.yaml");
    if (!fs.existsSync(configPath)) {
        return [];
    }
    const rawBytes = fs.readFileSync(configPath);
    const content = new TextDecoder("utf-8", { fatal: true }).decode(rawBytes);
    return parsePostFinishHooksYaml(content);
}
function assertValidTestCommands(sliceId, testCommands) {
    const isValidArray = Array.isArray(testCommands) &&
        testCommands.length > 0 &&
        testCommands.every((command) => typeof command === "string" && command.trim().length > 0);
    if (!isValidArray) {
        throw new Error(`Slice "${sliceId}" has no runnable test_commands recorded in .cw/state.json.\n  - Re-run verify_build_design.mjs with at least one non-empty --test "<command>" before finishing.`);
    }
}
function assertHeadMatchesVerifiedCommit(projectRoot, sliceId, status, verifiedCommit, headCommit) {
    if (typeof verifiedCommit !== "string" || verifiedCommit.length === 0) {
        throw new Error(`Git HEAD "${headCommit}" does not match verified source_commit "missing".\n  - Re-run Independent Verification and verify_build_design.mjs before finishing.`);
    }
    if (verifiedCommit === headCommit) {
        return;
    }
    if (status === "completed") {
        const isAllowedDrift = isOnlyCwOrExportedDocDrift(projectRoot, sliceId, verifiedCommit, headCommit);
        if (isAllowedDrift) {
            return;
        }
    }
    throw new Error(`Git HEAD "${headCommit}" does not match verified source_commit "${verifiedCommit}".\n  - Re-run Independent Verification and verify_build_design.mjs before finishing.`);
}
function isOnlyCwOrExportedDocDrift(projectRoot, sliceId, verifiedCommit, headCommit) {
    try {
        const diffOutput = execFileSync("git", ["-C", projectRoot, "diff", "--name-only", `${verifiedCommit}..${headCommit}`], { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
        const changedPaths = diffOutput
            .split(/\r?\n/)
            .map((line) => line.trim())
            .filter((line) => line.length > 0);
        const exportedDocPath = `docs/designs/${sliceId}.md`;
        for (const changedPath of changedPaths) {
            const isInsideCw = changedPath.startsWith(".cw/");
            const isExportedDoc = changedPath === exportedDocPath;
            if (!isInsideCw && !isExportedDoc) {
                return false;
            }
        }
        return true;
    }
    catch {
        return false;
    }
}
function runPostFinishHooks(hooks, projectRoot, hookEnvironment, hookTimeoutMs) {
    const results = [];
    for (let index = 0; index < hooks.length; index += 1) {
        const command = hooks[index];
        const proc = spawnSync(command, {
            shell: true,
            cwd: projectRoot,
            encoding: "utf8",
            timeout: hookTimeoutMs,
            env: hookEnvironment,
        });
        if (proc.error === undefined && proc.status === 0) {
            results.push({
                command,
                ok: true,
                exit_code: 0,
            });
            continue;
        }
        const exitCode = typeof proc.status === "number" ? proc.status : null;
        const { detail, errorSummary } = describeHookFailure(proc, exitCode, hookTimeoutMs);
        let warningLine = `[cw-build:finish] WARNING: post-finish hook #${index + 1} failed (${detail}): ${command}`;
        if (errorSummary.length > 0) {
            warningLine = `${warningLine} — ${errorSummary}`;
        }
        process.stderr.write(`${warningLine}\n`);
        const hookResult = {
            command,
            ok: false,
            exit_code: exitCode,
        };
        if (errorSummary.length > 0) {
            hookResult.error = errorSummary;
        }
        results.push(hookResult);
    }
    return results;
}
function describeHookFailure(proc, exitCode, hookTimeoutMs) {
    if (proc.error !== undefined) {
        const errnoCode = proc.error.code;
        if (errnoCode === "ETIMEDOUT") {
            return {
                detail: "timeout",
                errorSummary: truncateErrorSummary(`Hook timed out after ${hookTimeoutMs}ms (ETIMEDOUT)`),
            };
        }
        return {
            detail: "spawn error",
            errorSummary: truncateErrorSummary(proc.error.message),
        };
    }
    let detail = "error";
    if (exitCode !== null) {
        detail = `exit ${exitCode}`;
    }
    else if (proc.signal !== null) {
        detail = `signal ${proc.signal}`;
    }
    const stderrText = typeof proc.stderr === "string" ? proc.stderr.trim() : "";
    const stdoutText = typeof proc.stdout === "string" ? proc.stdout.trim() : "";
    let rawErrorText = stderrText;
    if (rawErrorText.length === 0) {
        rawErrorText = stdoutText;
    }
    return {
        detail,
        errorSummary: truncateErrorSummary(rawErrorText),
    };
}
function truncateErrorSummary(rawText) {
    if (rawText.length === 0) {
        return "";
    }
    const firstLine = rawText.split(/\r?\n/)[0].trim();
    if (firstLine.length <= MAX_HOOK_ERROR_LENGTH) {
        return firstLine;
    }
    return `${firstLine.slice(0, MAX_HOOK_ERROR_LENGTH - 3)}...`;
}
// WHY: Kept locally without importing cw-design so cw-build remains a zero-cross-skill standalone package.
function stripInlineComment(raw) {
    let inSingle = false;
    let inDouble = false;
    for (let index = 0; index < raw.length; index += 1) {
        const character = raw[index];
        if (character === "'" && !inDouble) {
            if (inSingle && index + 1 < raw.length && raw[index + 1] === "'") {
                index += 1;
                continue;
            }
            inSingle = !inSingle;
            continue;
        }
        if (character === "\\" && inDouble) {
            index += 1;
            continue;
        }
        if (character === '"' && !inSingle) {
            inDouble = !inDouble;
            continue;
        }
        if (character === "#" && !inSingle && !inDouble) {
            if (index === 0 || /\s/.test(raw[index - 1])) {
                return raw.slice(0, index).trim();
            }
        }
    }
    return raw.trim();
}
function unescapeDoubleQuoted(inner) {
    let output = "";
    for (let index = 0; index < inner.length; index += 1) {
        const character = inner[index];
        if (character === "\\" && index + 1 < inner.length) {
            const nextCharacter = inner[index + 1];
            if (nextCharacter === '"' || nextCharacter === "\\") {
                output += nextCharacter;
                index += 1;
                continue;
            }
        }
        output += character;
    }
    return output.trim();
}
function parseScalarValue(rawValue) {
    const cleaned = stripInlineComment(rawValue);
    if (cleaned === "" || cleaned === "null" || cleaned === "~") {
        return "";
    }
    if (cleaned.length >= 2 && cleaned.startsWith('"') && cleaned.endsWith('"')) {
        return unescapeDoubleQuoted(cleaned.slice(1, -1));
    }
    if (cleaned.length >= 2 && cleaned.startsWith("'") && cleaned.endsWith("'")) {
        return cleaned.slice(1, -1).replace(/''/g, "'").trim();
    }
    return cleaned;
}
function parseInlineArray(cleanedValue) {
    const inner = cleanedValue.slice(1, -1).trim();
    if (inner.length === 0) {
        return [];
    }
    const rawItems = [];
    let current = "";
    let inSingle = false;
    let inDouble = false;
    for (let index = 0; index < inner.length; index += 1) {
        const character = inner[index];
        if (character === "'" && !inDouble) {
            if (inSingle && index + 1 < inner.length && inner[index + 1] === "'") {
                current += "''";
                index += 1;
                continue;
            }
            inSingle = !inSingle;
            current += character;
            continue;
        }
        if (character === "\\" && inDouble && index + 1 < inner.length) {
            current += character + inner[index + 1];
            index += 1;
            continue;
        }
        if (character === '"' && !inSingle) {
            inDouble = !inDouble;
            current += character;
            continue;
        }
        if (character === "," && !inSingle && !inDouble) {
            rawItems.push(current);
            current = "";
            continue;
        }
        current += character;
    }
    rawItems.push(current);
    const hooks = [];
    for (const rawItem of rawItems) {
        const parsedItem = parseScalarValue(rawItem);
        if (parsedItem.length > 0) {
            hooks.push(parsedItem);
        }
    }
    return hooks;
}
function parsePostFinishHooksYaml(content) {
    const hooks = [];
    const stack = [];
    const lines = content.replace(/^\uFEFF/, "").split(/\r?\n/);
    let isInsideHooksList = false;
    let hooksKeyIndent = 0;
    for (const rawLine of lines) {
        const trimmed = rawLine.trim();
        if (trimmed === "" || trimmed.startsWith("#")) {
            continue;
        }
        const indentMatch = rawLine.match(/^(\s*)/);
        let indent = 0;
        if (indentMatch !== null) {
            indent = indentMatch[1].replace(/\t/g, "  ").length;
        }
        if (isInsideHooksList) {
            const listItemMatch = trimmed.match(/^-\s+(.*)$/);
            if (listItemMatch !== null && indent >= hooksKeyIndent) {
                const parsedHook = parseScalarValue(listItemMatch[1]);
                if (parsedHook.length > 0) {
                    hooks.push(parsedHook);
                }
                continue;
            }
            if (trimmed === "-" && indent >= hooksKeyIndent) {
                continue;
            }
            isInsideHooksList = false;
        }
        const kvMatch = trimmed.match(/^([A-Za-z0-9_-]+)\s*:(.*)$/);
        if (!kvMatch) {
            continue;
        }
        const key = kvMatch[1];
        const rest = kvMatch[2].trim();
        while (stack.length > 0 && stack[stack.length - 1].indent >= indent) {
            stack.pop();
        }
        const fullPath = [...stack.map((entry) => entry.key), key].join(".");
        const cleanedRest = stripInlineComment(rest);
        if (fullPath === "build.post_finish.hooks") {
            if (cleanedRest === "") {
                isInsideHooksList = true;
                hooksKeyIndent = indent;
                stack.push({ indent, key });
                continue;
            }
            if (cleanedRest.startsWith("[") && cleanedRest.endsWith("]")) {
                return parseInlineArray(cleanedRest);
            }
        }
        if (cleanedRest === "") {
            stack.push({ indent, key });
        }
    }
    return hooks;
}
function main(argv) {
    try {
        const parsed = parseArgs({
            args: argv,
            allowPositionals: true,
            options: {
                "export-doc": { type: "boolean", default: false },
                headless: { type: "boolean", default: false },
            },
        });
        if (parsed.positionals.length !== 1) {
            throw new Error("Usage: node finish_build.mjs <build_design_path> [--export-doc] [--headless]");
        }
        const result = finishBuild({
            buildDesignPath: parsed.positionals[0],
            exportDoc: parsed.values["export-doc"],
            headless: parsed.values.headless,
        });
        process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
        return 0;
    }
    catch (error) {
        const message = error instanceof Error ? error.message : String(error);
        process.stderr.write(`[cw-build:finish] FAILED:\n  - ${message}\n`);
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
