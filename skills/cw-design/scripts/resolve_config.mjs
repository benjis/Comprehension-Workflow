#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
export function defaultCwConfig() {
    return {
        design: {
            adversarial_review: {
                command: "",
            },
        },
        build: {
            verifier: {
                command: "",
            },
        },
    };
}
function stripInlineComment(raw) {
    let inSingle = false;
    let inDouble = false;
    for (let i = 0; i < raw.length; i += 1) {
        const ch = raw[i];
        if (ch === "'" && !inDouble) {
            inSingle = !inSingle;
            continue;
        }
        if (ch === '"' && !inSingle) {
            if (i > 0 && raw[i - 1] === "\\")
                continue;
            inDouble = !inDouble;
            continue;
        }
        if (ch === "#" && !inSingle && !inDouble) {
            if (i === 0 || /\s/.test(raw[i - 1])) {
                return raw.slice(0, i).trim();
            }
        }
    }
    return raw.trim();
}
function parseScalarValue(rawValue) {
    const cleaned = stripInlineComment(rawValue);
    if (cleaned === "" || cleaned === "null" || cleaned === "~") {
        return "";
    }
    if (cleaned.length >= 2 && cleaned.startsWith('"') && cleaned.endsWith('"')) {
        return cleaned.slice(1, -1).replace(/\\"/g, '"').replace(/\\\\/g, "\\").trim();
    }
    if (cleaned.length >= 2 && cleaned.startsWith("'") && cleaned.endsWith("'")) {
        return cleaned.slice(1, -1).replace(/''/g, "'").trim();
    }
    return cleaned;
}
export function parseCwConfigYaml(content) {
    const config = defaultCwConfig();
    const stack = [];
    const lines = content.replace(/^\uFEFF/, "").split(/\r?\n/);
    for (const rawLine of lines) {
        const trimmed = rawLine.trim();
        if (trimmed === "" || trimmed.startsWith("#")) {
            continue;
        }
        const indentMatch = rawLine.match(/^(\s*)/);
        const indent = indentMatch ? indentMatch[1].replace(/\t/g, "  ").length : 0;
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
        if (cleanedRest === "") {
            stack.push({ indent, key });
            continue;
        }
        const value = parseScalarValue(rest);
        if (fullPath === "design.adversarial_review.command") {
            config.design.adversarial_review.command = value;
        }
        else if (fullPath === "build.verifier.command") {
            config.build.verifier.command = value;
        }
    }
    return config;
}
export function resolveCwConfig(projectDir) {
    const resolvedProject = path.resolve(projectDir);
    if (!fs.existsSync(resolvedProject) || !fs.statSync(resolvedProject).isDirectory()) {
        throw new Error(`Project directory not found: ${resolvedProject}`);
    }
    const configPath = path.join(resolvedProject, ".cw", "config.yaml");
    if (!fs.existsSync(configPath)) {
        return {
            config_path: null,
            found: false,
            ...defaultCwConfig(),
        };
    }
    const rawBytes = fs.readFileSync(configPath);
    const content = new TextDecoder("utf-8", { fatal: true }).decode(rawBytes);
    const parsed = parseCwConfigYaml(content);
    return {
        config_path: configPath,
        found: true,
        ...parsed,
    };
}
function main(argv) {
    const projectDir = argv[0];
    if (!projectDir || argv.length !== 1 || projectDir.startsWith("-")) {
        process.stderr.write("Usage: node resolve_config.mjs <project_dir>\n");
        return 1;
    }
    try {
        const resolved = resolveCwConfig(projectDir);
        process.stdout.write(`${JSON.stringify(resolved, null, 2)}\n`);
        return 0;
    }
    catch (error) {
        const message = error instanceof Error ? error.message : String(error);
        process.stderr.write(`[cw-design:config] FAILED: ${message}\n`);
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
