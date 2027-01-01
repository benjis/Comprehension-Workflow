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
            post_finish: {
                hooks: [],
            },
            locked_paths: [],
            test: {
                shuffle_command: "",
            },
            mutation: {
                command: "",
            },
        },
    };
}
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
export function parseCwConfigYaml(content) {
    const config = defaultCwConfig();
    const stack = [];
    const lines = content.replace(/^\uFEFF/, "").split(/\r?\n/);
    let activeListPath = null;
    let listKeyIndent = 0;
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
        if (activeListPath !== null) {
            const listItemMatch = trimmed.match(/^-\s+(.*)$/);
            if (listItemMatch !== null && indent >= listKeyIndent) {
                const parsedItem = parseScalarValue(listItemMatch[1]);
                if (parsedItem.length > 0) {
                    if (activeListPath === "build.post_finish.hooks") {
                        config.build.post_finish.hooks.push(parsedItem);
                    }
                    else {
                        config.build.locked_paths.push(parsedItem);
                    }
                }
                continue;
            }
            if (trimmed === "-" && indent >= listKeyIndent) {
                continue;
            }
            activeListPath = null;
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
        if (fullPath === "build.post_finish.hooks" || fullPath === "build.locked_paths") {
            if (cleanedRest === "") {
                activeListPath = fullPath;
                listKeyIndent = indent;
                stack.push({ indent, key });
                continue;
            }
            if (cleanedRest.startsWith("[") && cleanedRest.endsWith("]")) {
                const parsedArray = parseInlineArray(cleanedRest);
                if (fullPath === "build.post_finish.hooks") {
                    config.build.post_finish.hooks = parsedArray;
                }
                else {
                    config.build.locked_paths = parsedArray;
                }
                continue;
            }
        }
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
        else if (fullPath === "build.test.shuffle_command") {
            config.build.test.shuffle_command = value;
        }
        else if (fullPath === "build.mutation.command") {
            config.build.mutation.command = value;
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
