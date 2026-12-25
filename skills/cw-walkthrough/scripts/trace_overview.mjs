const SUPPORTED_SCHEMA_VERSION = 1;
const HIGH_FAN_IN_THRESHOLD = 2;
const MAX_MERMAID_SUMMARY_LENGTH = 60;
const EMPTY_CELL_TEXT = "—";
const VALID_NODE_TYPES = new Set(["requirement", "design", "code", "test"]);
const REQUIREMENT_TO_DESIGN_RELATIONS = new Set([
    "realized_by",
    "bounded_by",
    "constrained_by",
]);
const TEST_EDGE_RELATIONS = new Set(["verified_by", "exercised_by"]);
const MERMAID_RESERVED_IDS = new Set([
    "end",
    "class",
    "click",
    "style",
    "subgraph",
    "graph",
    "flowchart",
]);
export function buildTraceOverview(input) {
    const parsedOutcome = parseTraceDocument(input);
    if (parsedOutcome.ok === false) {
        return parsedOutcome;
    }
    const document = parsedOutcome.document;
    const codeAnalysis = analyzeCodeLinks(document.nodes, document.edges);
    const mermaid = renderMermaidGraph(document.nodes, document.edges, codeAnalysis.hotspotIds);
    const indexMarkdown = renderIndexMarkdown(document.nodes, document.edges, codeAnalysis.hotspotIds, codeAnalysis.unownedCodeNodes);
    return {
        ok: true,
        overview: {
            mermaid,
            index_markdown: indexMarkdown,
            hotspots: codeAnalysis.hotspots,
            symbol_tags: codeAnalysis.symbolTags,
        },
    };
}
function parseTraceDocument(input) {
    if (typeof input !== "object" || input === null || Array.isArray(input)) {
        return {
            ok: false,
            warning: "Skipped Traceability Overview: trace.json root must be a JSON object.",
        };
    }
    const record = input;
    if (record.schemaVersion !== SUPPORTED_SCHEMA_VERSION) {
        return {
            ok: false,
            warning: "Skipped Traceability Overview: trace.json has unsupported schemaVersion (expected 1).",
        };
    }
    if (Array.isArray(record.nodes) === false || Array.isArray(record.edges) === false) {
        return {
            ok: false,
            warning: "Skipped Traceability Overview: trace.json must include nodes and edges arrays.",
        };
    }
    const parsedNodes = [];
    const knownNodeIds = new Set();
    for (const rawNode of record.nodes) {
        const parsedNode = parseSingleNode(rawNode);
        if (parsedNode === null) {
            continue;
        }
        if (knownNodeIds.has(parsedNode.id) === true) {
            continue;
        }
        knownNodeIds.add(parsedNode.id);
        parsedNodes.push(parsedNode);
    }
    const parsedEdges = [];
    const seenEdgeKeys = new Set();
    for (const rawEdge of record.edges) {
        const parsedEdge = parseSingleEdge(rawEdge);
        if (parsedEdge === null) {
            continue;
        }
        const hasFromNode = knownNodeIds.has(parsedEdge.from);
        const hasToNode = knownNodeIds.has(parsedEdge.to);
        if (hasFromNode === false || hasToNode === false) {
            continue;
        }
        const edgeKey = `${parsedEdge.from}->${parsedEdge.to}:${parsedEdge.relation}`;
        if (seenEdgeKeys.has(edgeKey) === true) {
            continue;
        }
        seenEdgeKeys.add(edgeKey);
        parsedEdges.push(parsedEdge);
    }
    return {
        ok: true,
        document: {
            nodes: parsedNodes,
            edges: parsedEdges,
        },
    };
}
function parseSingleNode(rawNode) {
    if (typeof rawNode !== "object" || rawNode === null || Array.isArray(rawNode)) {
        return null;
    }
    const record = rawNode;
    if (typeof record.id !== "string" || record.id.trim() === "") {
        return null;
    }
    if (typeof record.type !== "string" || VALID_NODE_TYPES.has(record.type) === false) {
        return null;
    }
    let kind = "";
    if (typeof record.kind === "string") {
        kind = record.kind.trim();
    }
    let summary = "";
    if (typeof record.summary === "string") {
        summary = record.summary.trim();
    }
    let origin = "";
    if (typeof record.origin === "string") {
        origin = record.origin.trim();
    }
    let anchor = "";
    if (typeof record.anchor === "string") {
        anchor = record.anchor.trim();
    }
    return {
        id: record.id.trim(),
        type: record.type,
        kind,
        summary,
        origin,
        anchor,
    };
}
function parseSingleEdge(rawEdge) {
    if (typeof rawEdge !== "object" || rawEdge === null || Array.isArray(rawEdge)) {
        return null;
    }
    const record = rawEdge;
    if (typeof record.from !== "string" || record.from.trim() === "") {
        return null;
    }
    if (typeof record.to !== "string" || record.to.trim() === "") {
        return null;
    }
    if (typeof record.relation !== "string" || record.relation.trim() === "") {
        return null;
    }
    return {
        from: record.from.trim(),
        to: record.to.trim(),
        relation: record.relation.trim(),
    };
}
function analyzeCodeLinks(nodes, edges) {
    const nodeById = buildNodeLookupMap(nodes);
    const designToRequirements = new Map();
    const codeToDesigns = new Map();
    for (const edge of edges) {
        const fromNode = nodeById.get(edge.from);
        const toNode = nodeById.get(edge.to);
        if (fromNode === undefined || toNode === undefined) {
            continue;
        }
        const isRequirementToDesign = fromNode.type === "requirement" &&
            toNode.type === "design" &&
            REQUIREMENT_TO_DESIGN_RELATIONS.has(edge.relation) === true;
        if (isRequirementToDesign === true) {
            addToSetMap(designToRequirements, toNode.id, fromNode.id);
        }
        const isDesignToCode = fromNode.type === "design" && toNode.type === "code" && edge.relation === "implemented_by";
        if (isDesignToCode === true) {
            addToSetMap(codeToDesigns, toNode.id, fromNode.id);
        }
    }
    const hotspots = [];
    const hotspotIds = new Set();
    const symbolTags = {};
    const unownedCodeNodes = [];
    for (const node of nodes) {
        if (node.type !== "code") {
            continue;
        }
        const incomingDesignSet = codeToDesigns.get(node.id);
        const designIds = sortTraceIds(incomingDesignSet);
        if (designIds.length === 0) {
            unownedCodeNodes.push(node);
        }
        const transitiveRequirementSet = new Set();
        for (const designId of designIds) {
            const linkedReqs = designToRequirements.get(designId);
            if (linkedReqs !== undefined) {
                for (const reqId of linkedReqs) {
                    transitiveRequirementSet.add(reqId);
                }
            }
        }
        const requirementIds = sortTraceIds(transitiveRequirementSet);
        const isHotspot = designIds.length >= HIGH_FAN_IN_THRESHOLD || requirementIds.length >= HIGH_FAN_IN_THRESHOLD;
        if (isHotspot === true) {
            hotspotIds.add(node.id);
            hotspots.push({
                id: node.id,
                anchor: node.anchor,
                design_ids: designIds,
                requirement_ids: requirementIds,
            });
        }
        if (node.anchor !== "") {
            const combinedTags = [];
            for (const reqId of requirementIds) {
                combinedTags.push(reqId);
            }
            for (const designId of designIds) {
                combinedTags.push(designId);
            }
            symbolTags[node.anchor] = {
                tags: combinedTags,
                is_hotspot: isHotspot,
            };
        }
    }
    return {
        hotspots,
        hotspotIds,
        symbolTags,
        unownedCodeNodes,
    };
}
function renderMermaidGraph(nodes, edges, hotspotIds) {
    const nodeById = buildNodeLookupMap(nodes);
    const mermaidIdMap = buildMermaidIdMap(nodes);
    const declaredNodeIds = new Set();
    const lines = ["flowchart LR"];
    for (const edge of edges) {
        const fromNode = nodeById.get(edge.from);
        const toNode = nodeById.get(edge.to);
        if (fromNode === undefined || toNode === undefined) {
            continue;
        }
        const fromToken = formatMermaidNodeRef(fromNode, mermaidIdMap, declaredNodeIds, hotspotIds);
        const toToken = formatMermaidNodeRef(toNode, mermaidIdMap, declaredNodeIds, hotspotIds);
        const arrow = formatMermaidArrow(edge.relation);
        lines.push(`  ${fromToken} ${arrow} ${toToken}`);
    }
    for (const node of nodes) {
        if (declaredNodeIds.has(node.id) === true) {
            continue;
        }
        const standaloneToken = formatMermaidNodeRef(node, mermaidIdMap, declaredNodeIds, hotspotIds);
        lines.push(`  ${standaloneToken}`);
    }
    return lines.join("\n");
}
function renderIndexMarkdown(nodes, edges, hotspotIds, unownedCodeNodes) {
    const nodeById = buildNodeLookupMap(nodes);
    const outgoingEdges = buildOutgoingEdgeMap(edges);
    const linkedDesignIds = new Set();
    const rows = ["| Requirement | Design | Code | Test |", "| --- | --- | --- | --- |"];
    for (const node of nodes) {
        if (node.type !== "requirement") {
            continue;
        }
        const designIds = [];
        const designIdSet = new Set();
        const codeIds = [];
        const codeIdSet = new Set();
        const testIds = [];
        const testIdSet = new Set();
        const reqEdges = outgoingEdges.get(node.id) ?? [];
        for (const edge of reqEdges) {
            const targetNode = nodeById.get(edge.to);
            if (targetNode === undefined) {
                continue;
            }
            if (targetNode.type === "design" &&
                REQUIREMENT_TO_DESIGN_RELATIONS.has(edge.relation) === true) {
                linkedDesignIds.add(targetNode.id);
                if (designIdSet.has(targetNode.id) === false) {
                    designIdSet.add(targetNode.id);
                    designIds.push(targetNode.id);
                }
            }
            if (targetNode.type === "test" && edge.relation === "verified_by") {
                if (testIdSet.has(targetNode.id) === false) {
                    testIdSet.add(targetNode.id);
                    testIds.push(targetNode.id);
                }
            }
        }
        for (const designId of designIds) {
            const designEdges = outgoingEdges.get(designId) ?? [];
            for (const edge of designEdges) {
                const targetNode = nodeById.get(edge.to);
                if (targetNode === undefined) {
                    continue;
                }
                if (targetNode.type === "code" && edge.relation === "implemented_by") {
                    if (codeIdSet.has(targetNode.id) === false) {
                        codeIdSet.add(targetNode.id);
                        codeIds.push(targetNode.id);
                    }
                }
                if (targetNode.type === "test" && edge.relation === "verified_by") {
                    if (testIdSet.has(targetNode.id) === false) {
                        testIdSet.add(targetNode.id);
                        testIds.push(targetNode.id);
                    }
                }
            }
        }
        for (const codeId of codeIds) {
            const codeEdges = outgoingEdges.get(codeId) ?? [];
            for (const edge of codeEdges) {
                const targetNode = nodeById.get(edge.to);
                if (targetNode === undefined) {
                    continue;
                }
                if (targetNode.type === "test" && edge.relation === "exercised_by") {
                    if (testIdSet.has(targetNode.id) === false) {
                        testIdSet.add(targetNode.id);
                        testIds.push(targetNode.id);
                    }
                }
            }
        }
        const reqCell = `\`${node.id}\` ${escapeMarkdownCell(node.summary)}`;
        const designCell = formatDesignCell(designIds, nodeById);
        const codeCell = formatCodeCell(codeIds, nodeById, hotspotIds);
        const testCell = formatTestCell(testIds);
        rows.push(`| ${reqCell} | ${designCell} | ${codeCell} | ${testCell} |`);
    }
    const unlinkedDesignIds = [];
    for (const node of nodes) {
        if (node.type === "design" && linkedDesignIds.has(node.id) === false) {
            unlinkedDesignIds.push(node.id);
        }
    }
    const unownedCodeIds = [];
    for (const codeNode of unownedCodeNodes) {
        unownedCodeIds.push(codeNode.id);
    }
    if (unlinkedDesignIds.length > 0 || unownedCodeIds.length > 0) {
        const extraTestIds = [];
        const extraTestSet = new Set();
        const unlinkedSources = [...unlinkedDesignIds, ...unownedCodeIds];
        for (const sourceId of unlinkedSources) {
            const sourceEdges = outgoingEdges.get(sourceId) ?? [];
            for (const edge of sourceEdges) {
                const targetNode = nodeById.get(edge.to);
                if (targetNode !== undefined && targetNode.type === "test") {
                    if (extraTestSet.has(targetNode.id) === false) {
                        extraTestSet.add(targetNode.id);
                        extraTestIds.push(targetNode.id);
                    }
                }
            }
        }
        const designCell = formatDesignCell(unlinkedDesignIds, nodeById);
        const codeCell = formatCodeCell(unownedCodeIds, nodeById, hotspotIds);
        const testCell = formatTestCell(extraTestIds);
        rows.push(`| Unlinked / Unowned | ${designCell} | ${codeCell} | ${testCell} |`);
    }
    return rows.join("\n");
}
function buildNodeLookupMap(nodes) {
    const lookup = new Map();
    for (const node of nodes) {
        lookup.set(node.id, node);
    }
    return lookup;
}
function buildOutgoingEdgeMap(edges) {
    const outgoing = new Map();
    for (const edge of edges) {
        const existing = outgoing.get(edge.from);
        if (existing === undefined) {
            outgoing.set(edge.from, [edge]);
        }
        else {
            existing.push(edge);
        }
    }
    return outgoing;
}
function addToSetMap(targetMap, key, value) {
    const existing = targetMap.get(key);
    if (existing === undefined) {
        targetMap.set(key, new Set([value]));
    }
    else {
        existing.add(value);
    }
}
function sortTraceIds(values) {
    if (values === undefined) {
        return [];
    }
    const items = Array.from(values);
    items.sort((left, right) => left.localeCompare(right, "en", { numeric: true }));
    return items;
}
function buildMermaidIdMap(nodes) {
    const idMap = new Map();
    const usedIds = new Set();
    for (const node of nodes) {
        const candidate = sanitizeMermaidId(node.id);
        let uniqueId = candidate;
        let suffix = 2;
        while (usedIds.has(uniqueId) === true) {
            uniqueId = `${candidate}_${suffix}`;
            suffix += 1;
        }
        usedIds.add(uniqueId);
        idMap.set(node.id, uniqueId);
    }
    return idMap;
}
function sanitizeMermaidId(rawId) {
    const lowered = rawId.toLowerCase();
    const isReserved = MERMAID_RESERVED_IDS.has(lowered);
    const isSimpleIdentifier = /^[A-Za-z][A-Za-z0-9_]*$/.test(rawId);
    if (isReserved === false && isSimpleIdentifier === true) {
        return rawId;
    }
    const sanitized = rawId.replace(/[^A-Za-z0-9_]/g, "_");
    return `n_${sanitized}`;
}
function formatMermaidNodeRef(node, mermaidIdMap, declaredNodeIds, hotspotIds) {
    const mermaidId = mermaidIdMap.get(node.id) ?? sanitizeMermaidId(node.id);
    if (declaredNodeIds.has(node.id) === true) {
        return mermaidId;
    }
    declaredNodeIds.add(node.id);
    const label = buildMermaidLabel(node, hotspotIds.has(node.id));
    return `${mermaidId}["${label}"]`;
}
function buildMermaidLabel(node, isHotspot) {
    if (node.type === "requirement") {
        const summaryText = truncateMermaidText(node.summary);
        return sanitizeMermaidLabel(`${node.id}: ${summaryText}`);
    }
    if (node.type === "design") {
        const summaryText = truncateMermaidText(node.summary);
        let descriptor = node.kind;
        if (node.origin === "build-delta") {
            if (descriptor !== "") {
                descriptor = `${descriptor}, build-delta`;
            }
            else {
                descriptor = "build-delta";
            }
        }
        if (descriptor !== "") {
            return sanitizeMermaidLabel(`${node.id} (${descriptor}): ${summaryText}`);
        }
        return sanitizeMermaidLabel(`${node.id}: ${summaryText}`);
    }
    if (node.type === "code") {
        let baseLabel = `${node.id}: ${node.anchor}`;
        if (isHotspot === true) {
            baseLabel = `${baseLabel} [Hotspot]`;
        }
        return sanitizeMermaidLabel(baseLabel);
    }
    if (node.kind !== "") {
        return sanitizeMermaidLabel(`${node.id} (${node.kind}): ${node.anchor}`);
    }
    return sanitizeMermaidLabel(`${node.id}: ${node.anchor}`);
}
function truncateMermaidText(rawText) {
    const collapsed = rawText.replace(/\s+/g, " ").trim();
    if (collapsed.length <= MAX_MERMAID_SUMMARY_LENGTH) {
        return collapsed;
    }
    const sliced = collapsed.slice(0, MAX_MERMAID_SUMMARY_LENGTH).trimEnd();
    return `${sliced}…`;
}
function sanitizeMermaidLabel(rawLabel) {
    return rawLabel.replace(/\s+/g, " ").replace(/"/g, "'").trim();
}
function formatMermaidArrow(relation) {
    if (TEST_EDGE_RELATIONS.has(relation) === true) {
        return `-.->|${relation}|`;
    }
    return `-->|${relation}|`;
}
function escapeMarkdownCell(rawText) {
    return rawText.replace(/\s+/g, " ").replace(/\|/g, "\\|").trim();
}
function formatDesignCell(designIds, nodeById) {
    if (designIds.length === 0) {
        return EMPTY_CELL_TEXT;
    }
    const parts = [];
    for (const designId of designIds) {
        const designNode = nodeById.get(designId);
        if (designNode !== undefined && designNode.origin === "build-delta") {
            parts.push(`\`${designId}\` (build-delta)`);
        }
        else {
            parts.push(`\`${designId}\``);
        }
    }
    return parts.join(", ");
}
function formatCodeCell(codeIds, nodeById, hotspotIds) {
    if (codeIds.length === 0) {
        return EMPTY_CELL_TEXT;
    }
    const parts = [];
    for (const codeId of codeIds) {
        const codeNode = nodeById.get(codeId);
        let anchorText = "";
        if (codeNode !== undefined && codeNode.anchor !== "") {
            anchorText = ` (\`${escapeMarkdownCell(codeNode.anchor)}\`)`;
        }
        let hotspotBadge = "";
        if (hotspotIds.has(codeId) === true) {
            hotspotBadge = " 🔥";
        }
        parts.push(`\`${codeId}\`${anchorText}${hotspotBadge}`);
    }
    return parts.join(", ");
}
function formatTestCell(testIds) {
    if (testIds.length === 0) {
        return EMPTY_CELL_TEXT;
    }
    const parts = [];
    for (const testId of testIds) {
        parts.push(`\`${testId}\``);
    }
    return parts.join(", ");
}
