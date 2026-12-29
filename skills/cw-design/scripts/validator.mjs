const REQUIRED_SECTIONS = [
    { id: "goal", en: "Goal & Scope", zh: "目标与范围", requiredSubsections: [] },
    { id: "usage", en: "Usage", zh: "用法", requiredSubsections: [] },
    {
        id: "rules",
        en: "Business Rules",
        zh: "核心业务逻辑",
        requiredSubsections: [
            { en: "Core Rules", zh: "核心规则" },
            { en: "Product Edge Cases", zh: "业务边界情况" },
        ],
    },
    {
        id: "assumptions",
        en: "Assumptions & Trade-offs",
        zh: "前提与关键取舍",
        requiredSubsections: [
            { en: "Assumptions", zh: "假设" },
            { en: "Irreversible Trade-offs", zh: "不可逆取舍" },
        ],
    },
    {
        id: "architecture",
        en: "Architecture & Data",
        zh: "架构与数据",
        requiredSubsections: [{ en: "Blast Radius", zh: "影响范围" }],
    },
];
const RESERVED_MERMAID_IDS = new Set(["end", "class", "click", "style", "subgraph"]);
const ABSTRACT_PLACEHOLDER_RE = /<(?:input|object|value)>/;
const TEMPLATE_PLACEHOLDER_RE = /\{\{[^{}\n]+\}\}/;
const ESCAPE_HATCH_RE = /^(?:None|无)\s*[—–-]\s*\S+/;
const BLAST_RADIUS_GROUP_HEADING_RE = /^[-*+]\s+(?:(?:🟢|🟡|🔴)\s*)?\*\*[^*]+\*\*(?:\s*[（(][^）)]*[）)])?\s*$/u;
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
export function validateBlastRadiusPathToken(rawPath) {
    if (rawPath.length === 0 ||
        /\s/.test(rawPath) ||
        rawPath.includes("\\") ||
        rawPath.startsWith("/") ||
        /^[A-Za-z]:/.test(rawPath) ||
        rawPath.startsWith("./") ||
        rawPath.split("/").includes("..")) {
        return 'must be a repo-relative POSIX path without leading "./", "/", "..", backslashes, or spaces.';
    }
    const hasPathSeparator = rawPath.includes("/");
    const hasFileExtension = /\.[A-Za-z0-9]+$/.test(rawPath);
    const isKnownRootFile = KNOWN_ROOT_EXTENSIONLESS_FILES.has(rawPath);
    if (!hasPathSeparator && !hasFileExtension && !isKnownRootFile) {
        return 'must include a path separator "/", a file extension, or a known root filename (e.g., Makefile, Dockerfile).';
    }
    return null;
}
export function extractTitle(content) {
    for (const rawLine of content.split(/\r?\n/)) {
        const trimmed = rawLine.trim();
        if (trimmed.length === 0)
            continue;
        const match = /^#\s+(.+)$/.exec(trimmed);
        return match ? match[1].trim() : null;
    }
    return null;
}
export function validateDraft(content, _draftPath) {
    const issues = [];
    if (content.trim().length === 0) {
        return { ok: false, issues: [{ line: 1, message: "Draft file is empty." }] };
    }
    const lines = content.split(/\r?\n/);
    validateLeadingTitle(lines, issues);
    const parsed = scanMarkdownStructure(lines);
    validateSectionsAndSubsections(lines, parsed.headings, issues);
    validatePlaceholders(lines, parsed.codeBlocks, parsed.codeBlockLines, issues);
    validateHtmlTags(lines, parsed.codeBlockLines, issues);
    validateMermaidBlocks(parsed.codeBlocks, issues);
    issues.sort((a, b) => a.line - b.line);
    return { ok: issues.length === 0, issues };
}
function validateLeadingTitle(lines, issues) {
    for (let i = 0; i < lines.length; i += 1) {
        const trimmed = lines[i].trim();
        if (trimmed.length === 0)
            continue;
        if (!/^#\s+\S+/.test(trimmed)) {
            issues.push({
                line: i + 1,
                message: 'Draft must start with an H1 title (e.g., "# Slice Title").',
            });
        }
        return;
    }
}
function scanMarkdownStructure(lines) {
    const headings = [];
    const codeBlocks = [];
    const codeBlockLines = new Set();
    let currentSectionId = null;
    let activeFence = null;
    for (let i = 0; i < lines.length; i += 1) {
        const lineNo = i + 1;
        const line = lines[i];
        if (activeFence) {
            codeBlockLines.add(lineNo);
            const closeRe = new RegExp(`^\\s*${activeFence.marker}{3,}\\s*$`);
            if (closeRe.test(line)) {
                activeFence.block.endLine = lineNo;
                codeBlocks.push(activeFence.block);
                activeFence = null;
            }
            else {
                activeFence.block.lines.push({ line: lineNo, text: line });
            }
            continue;
        }
        const fenceMatch = /^\s*(`{3,}|~{3,})\s*([^\s]*)/.exec(line);
        if (fenceMatch) {
            codeBlockLines.add(lineNo);
            activeFence = {
                marker: fenceMatch[1][0],
                block: {
                    lang: fenceMatch[2].toLowerCase(),
                    startLine: lineNo,
                    endLine: lineNo,
                    sectionId: currentSectionId,
                    lines: [],
                },
            };
            continue;
        }
        const h2 = /^##\s+(.+?)\s*$/.exec(line);
        if (h2) {
            const text = h2[1].trim();
            const matched = REQUIRED_SECTIONS.find((s) => matchesHeading(text, s.en, s.zh));
            currentSectionId = matched ? matched.id : null;
            headings.push({ level: 2, text, line: lineNo, sectionId: matched?.id });
            continue;
        }
        const h3 = /^###\s+(.+?)\s*$/.exec(line);
        if (h3) {
            headings.push({
                level: 3,
                text: h3[1].trim(),
                line: lineNo,
                sectionId: currentSectionId ?? undefined,
            });
        }
    }
    return { headings, codeBlocks, codeBlockLines };
}
function matchesHeading(actual, en, zh) {
    const normalized = actual.replace(/\s*[（(].*[)）]\s*$/, "").trim();
    return normalized === en || normalized === zh;
}
function validateSectionsAndSubsections(lines, headings, issues) {
    const h2Headings = headings.filter((h) => h.level === 2);
    const foundPositions = new Map();
    for (const h of h2Headings) {
        if (h.sectionId && !foundPositions.has(h.sectionId)) {
            foundPositions.set(h.sectionId, h);
        }
    }
    let previousLine = 0;
    let previousLabel = "";
    for (const spec of REQUIRED_SECTIONS) {
        const match = foundPositions.get(spec.id);
        if (!match) {
            issues.push({
                line: previousLine || 1,
                message: `Missing required section "## ${spec.en}" (or "## ${spec.zh}").`,
            });
            continue;
        }
        if (match.line < previousLine) {
            issues.push({
                line: match.line,
                message: `Section order invalid — expected "${previousLabel}" before "## ${spec.en}" (or "## ${spec.zh}").`,
            });
        }
        previousLine = match.line;
        previousLabel = `## ${spec.en} / ## ${spec.zh}`;
    }
    for (const spec of REQUIRED_SECTIONS) {
        const sectionHeading = foundPositions.get(spec.id);
        if (!sectionHeading || spec.requiredSubsections.length === 0)
            continue;
        const sectionEndLine = nextHeadingLine(headings, sectionHeading.line, 2, lines.length + 1);
        const subHeadings = headings.filter((h) => h.level === 3 && h.line > sectionHeading.line && h.line < sectionEndLine);
        for (const sub of spec.requiredSubsections) {
            const subMatch = subHeadings.find((h) => matchesHeading(h.text, sub.en, sub.zh));
            if (!subMatch) {
                issues.push({
                    line: sectionHeading.line,
                    message: `Missing required subsection "### ${sub.en}" (or "### ${sub.zh}") under "## ${spec.en}" / "## ${spec.zh}".`,
                });
                continue;
            }
            const subEndLine = nextHeadingLine(headings, subMatch.line, 3, sectionEndLine);
            if (sub.en === "Blast Radius") {
                validateBlastRadiusSection(lines, subMatch.line, subEndLine, issues);
                continue;
            }
            if (!hasSubstantiveSubsectionBody(lines, subMatch.line, subEndLine)) {
                issues.push({
                    line: subMatch.line,
                    message: `Subsection "### ${sub.en}" (or "### ${sub.zh}") must include a list, table, or explicit "None — ..." / "无 — ..." escape hatch.`,
                });
            }
        }
    }
}
function validateBlastRadiusSection(lines, startLine, endLine, issues) {
    const escapeHatchLines = [];
    const nonEscapeContentLines = [];
    let validPathCount = 0;
    let hasLineIssue = false;
    let fenceMarker = null;
    for (let lineNo = startLine + 1; lineNo < endLine; lineNo += 1) {
        const rawLine = lines[lineNo - 1];
        const trimmed = rawLine.trim();
        if (fenceMarker !== null) {
            const closeRe = new RegExp(`^\\s*${fenceMarker}{3,}\\s*$`);
            if (closeRe.test(rawLine)) {
                fenceMarker = null;
            }
            continue;
        }
        if (trimmed.startsWith("<details")) {
            break;
        }
        if (trimmed.length === 0 || trimmed.startsWith(">") || /^<!--.*-->$/.test(trimmed)) {
            continue;
        }
        const fenceMatch = /^\s*(`{3,}|~{3,})/.exec(rawLine);
        if (fenceMatch !== null) {
            fenceMarker = fenceMatch[1][0];
            nonEscapeContentLines.push(lineNo);
            hasLineIssue = true;
            issues.push({
                line: lineNo,
                message: "Blast Radius must not contain fenced code blocks; list repo-relative paths as bullet items.",
            });
            continue;
        }
        if (ESCAPE_HATCH_RE.test(trimmed)) {
            escapeHatchLines.push(lineNo);
            continue;
        }
        if (BLAST_RADIUS_GROUP_HEADING_RE.test(trimmed)) {
            nonEscapeContentLines.push(lineNo);
            continue;
        }
        nonEscapeContentLines.push(lineNo);
        if (!/^\s*[-*+]\s+/.test(rawLine)) {
            hasLineIssue = true;
            issues.push({
                line: lineNo,
                message: "Blast Radius entry must be an unordered bullet starting with a backtick-wrapped repo-relative POSIX path (e.g., - `src/module/file.ts` — reason).",
            });
            continue;
        }
        const pathMatch = /^\s*[-*+]\s+`([^`\r\n]+)`/.exec(rawLine);
        if (!pathMatch) {
            hasLineIssue = true;
            issues.push({
                line: lineNo,
                message: "Blast Radius entry must start with a backtick-wrapped repo-relative POSIX path (e.g., - `src/module/file.ts` — reason).",
            });
            continue;
        }
        const rawPath = pathMatch[1];
        const pathError = validateBlastRadiusPathToken(rawPath);
        if (pathError !== null) {
            hasLineIssue = true;
            issues.push({
                line: lineNo,
                message: `Invalid Blast Radius path "${rawPath}" — ${pathError}`,
            });
            continue;
        }
        validPathCount += 1;
    }
    if (escapeHatchLines.length > 0 && nonEscapeContentLines.length > 0) {
        issues.push({
            line: nonEscapeContentLines[0],
            message: 'Blast Radius cannot mix a greenfield escape hatch ("None — ..." / "无 — ...") with file path entries or group headings.',
        });
        return;
    }
    if (escapeHatchLines.length === 0 && validPathCount === 0 && !hasLineIssue) {
        issues.push({
            line: startLine,
            message: 'Subsection "### Blast Radius" (or "### 影响范围") must include at least one valid backtick-wrapped repo-relative path entry or an explicit "None — ..." / "无 — ..." escape hatch.',
        });
    }
}
function nextHeadingLine(headings, afterLine, maxLevel, fallback) {
    const next = headings.find((h) => h.line > afterLine && h.level <= maxLevel);
    return next ? next.line : fallback;
}
function hasSubstantiveSubsectionBody(lines, startLine, endLine) {
    let inDetails = false;
    for (let lineNo = startLine + 1; lineNo < endLine; lineNo += 1) {
        const trimmed = lines[lineNo - 1].trim();
        if (trimmed.startsWith("<details")) {
            inDetails = true;
            continue;
        }
        if (trimmed.startsWith("</details>")) {
            inDetails = false;
            continue;
        }
        if (inDetails || trimmed.length === 0 || trimmed.startsWith(">"))
            continue;
        if (/^[-*+]\s+\S+/.test(trimmed))
            return true;
        if (/^\d+\.\s+\S+/.test(trimmed))
            return true;
        if (/^\|.+\|$/.test(trimmed) && !/^\|[\s:-]+\|$/.test(trimmed))
            return true;
        if (ESCAPE_HATCH_RE.test(trimmed))
            return true;
    }
    return false;
}
function stripInlineCode(line) {
    return line.replace(/`[^`]*`/g, "");
}
function validatePlaceholders(lines, codeBlocks, codeBlockLines, issues) {
    for (let i = 0; i < lines.length; i += 1) {
        const lineNo = i + 1;
        if (codeBlockLines.has(lineNo))
            continue;
        const match = TEMPLATE_PLACEHOLDER_RE.exec(stripInlineCode(lines[i]));
        if (match) {
            issues.push({
                line: lineNo,
                message: `Unfilled template placeholder "${match[0]}". Replace with concrete content.`,
            });
        }
    }
    for (const block of codeBlocks) {
        if (block.sectionId !== "architecture" || block.lang === "mermaid")
            continue;
        for (const entry of block.lines) {
            const match = ABSTRACT_PLACEHOLDER_RE.exec(entry.text);
            if (match) {
                issues.push({
                    line: entry.line,
                    message: `Abstract placeholder "${match[0]}" in Architecture & Data skeleton. Use a concrete domain-realistic example value.`,
                });
            }
        }
    }
}
function validateHtmlTags(lines, codeBlockLines, issues) {
    let detailsOpen = 0;
    let detailsClose = 0;
    let summaryOpen = 0;
    let summaryClose = 0;
    let lastDetailsLine = 1;
    let lastSummaryLine = 1;
    for (let i = 0; i < lines.length; i += 1) {
        const lineNo = i + 1;
        if (codeBlockLines.has(lineNo))
            continue;
        const line = stripInlineCode(lines[i]);
        const dOpen = (line.match(/<details\b[^>]*>/gi) ?? []).length;
        const dClose = (line.match(/<\/details>/gi) ?? []).length;
        if (dOpen > 0 || dClose > 0)
            lastDetailsLine = lineNo;
        detailsOpen += dOpen;
        detailsClose += dClose;
        const sOpen = (line.match(/<summary\b[^>]*>/gi) ?? []).length;
        const sClose = (line.match(/<\/summary>/gi) ?? []).length;
        if (sOpen > 0 || sClose > 0)
            lastSummaryLine = lineNo;
        summaryOpen += sOpen;
        summaryClose += sClose;
    }
    if (detailsOpen !== detailsClose) {
        issues.push({
            line: lastDetailsLine,
            message: `Unbalanced <details> tags (${detailsOpen} opened, ${detailsClose} closed). Close every Agent Guardrails block with </details>.`,
        });
    }
    if (summaryOpen !== summaryClose) {
        issues.push({
            line: lastSummaryLine,
            message: `Unbalanced <summary> tags (${summaryOpen} opened, ${summaryClose} closed). Close every <summary> tag with </summary>.`,
        });
    }
}
function validateMermaidBlocks(codeBlocks, issues) {
    for (const block of codeBlocks) {
        if (block.lang !== "mermaid")
            continue;
        const header = block.lines.find((l) => l.text.trim().length > 0)?.text.trim() ?? "";
        if (!/^(?:flowchart|graph|stateDiagram-v2)\b/.test(header))
            continue;
        for (const entry of block.lines.slice(1)) {
            const trimmed = entry.text.trim();
            if (trimmed.length === 0 || trimmed.startsWith("%%") || trimmed === "end")
                continue;
            const nodeMatches = trimmed.matchAll(/\b([A-Za-z_][A-Za-z0-9_-]*)\s*\[([^\]]+)\]/g);
            for (const m of nodeMatches) {
                const nodeId = m[1];
                const rawLabel = m[2].trim();
                if (RESERVED_MERMAID_IDS.has(nodeId)) {
                    issues.push({
                        line: entry.line,
                        message: `Mermaid reserved keyword "${nodeId}" used as node ID. Use a prefixed snake_case ID instead.`,
                    });
                }
                const isQuoted = rawLabel.startsWith('"') && rawLabel.endsWith('"');
                if (!isQuoted && /[#()]/.test(rawLabel)) {
                    issues.push({
                        line: entry.line,
                        message: `Mermaid node label [${rawLabel}] contains special characters (# or ()) without double quotes.`,
                    });
                }
            }
        }
    }
}
