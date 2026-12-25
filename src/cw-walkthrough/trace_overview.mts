export interface ReadingOrderItem {
  anchor: string;
  is_hotspot: boolean;
  design_count: number;
  requirement_count: number;
}

export interface SymbolDesignItem {
  kind: string;
  origin: string;
  summary: string;
}

export interface SymbolTestItem {
  anchor: string;
  kind: string;
}

export interface SymbolContext {
  requirements: string[];
  designs: SymbolDesignItem[];
  tests: SymbolTestItem[];
  is_hotspot: boolean;
}

export interface TraceGuide {
  reading_order: ReadingOrderItem[];
  symbol_context: Record<string, SymbolContext>;
}

export type TraceGuideOutcome = { ok: true; guide: TraceGuide } | { ok: false; warning: string };

type TraceNodeType = "requirement" | "design" | "code" | "test";

interface ParsedTraceNode {
  id: string;
  type: TraceNodeType;
  kind: string;
  summary: string;
  origin: string;
  anchor: string;
}

interface ParsedTraceEdge {
  from: string;
  to: string;
  relation: string;
}

interface ParsedTraceDocument {
  nodes: ParsedTraceNode[];
  edges: ParsedTraceEdge[];
}

interface GraphIndex {
  nodeById: Map<string, ParsedTraceNode>;
  designToRequirementIds: Map<string, Set<string>>;
  codeToDesignIds: Map<string, Set<string>>;
  sourceToTestIds: Map<string, Set<string>>;
}

const SUPPORTED_SCHEMA_VERSION = 1;
const HIGH_FAN_IN_THRESHOLD = 2;
const ACCEPTANCE_TEST_KIND = "acceptance";

const VALID_NODE_TYPES = new Set<string>(["requirement", "design", "code", "test"]);
const REQUIREMENT_TO_DESIGN_RELATIONS = new Set<string>([
  "realized_by",
  "bounded_by",
  "constrained_by",
]);

export function buildTraceGuide(input: unknown): TraceGuideOutcome {
  const parsedOutcome = parseTraceDocument(input);
  if (parsedOutcome.ok === false) {
    return parsedOutcome;
  }

  const document = parsedOutcome.document;
  const graphIndex = buildGraphIndex(document.nodes, document.edges);
  const codeNodesByAnchor = groupCodeNodesByAnchor(document.nodes);

  const readingOrder: ReadingOrderItem[] = [];
  const symbolContext: Record<string, SymbolContext> = {};

  for (const [anchor, codeNodes] of codeNodesByAnchor.entries()) {
    const designIdSet = collectLinkedDesignIds(codeNodes, graphIndex.codeToDesignIds);
    const designIds = sortTraceIds(designIdSet);

    const requirementIdSet = collectLinkedRequirementIds(
      designIds,
      graphIndex.designToRequirementIds,
    );
    const requirementIds = sortTraceIds(requirementIdSet);

    const testIdSet = collectCoveringTestIds(
      codeNodes,
      designIds,
      requirementIds,
      graphIndex.sourceToTestIds,
    );

    const isHotspot =
      designIds.length >= HIGH_FAN_IN_THRESHOLD || requirementIds.length >= HIGH_FAN_IN_THRESHOLD;

    readingOrder.push({
      anchor,
      is_hotspot: isHotspot,
      design_count: designIds.length,
      requirement_count: requirementIds.length,
    });

    const requirements = buildRequirementSummaries(requirementIds, graphIndex.nodeById);
    const designs = buildDesignSummaries(designIds, graphIndex.nodeById);
    const tests = buildTestItems(testIdSet, graphIndex.nodeById);

    symbolContext[anchor] = {
      requirements,
      designs,
      tests,
      is_hotspot: isHotspot,
    };
  }

  sortReadingOrder(readingOrder);

  return {
    ok: true,
    guide: {
      reading_order: readingOrder,
      symbol_context: symbolContext,
    },
  };
}

function parseTraceDocument(
  input: unknown,
): { ok: true; document: ParsedTraceDocument } | { ok: false; warning: string } {
  if (typeof input !== "object" || input === null || Array.isArray(input)) {
    return {
      ok: false,
      warning: "Skipped Trace Guide: trace.json root must be a JSON object.",
    };
  }

  const record = input as Record<string, unknown>;
  if (record.schemaVersion !== SUPPORTED_SCHEMA_VERSION) {
    return {
      ok: false,
      warning: "Skipped Trace Guide: trace.json has unsupported schemaVersion (expected 1).",
    };
  }

  if (Array.isArray(record.nodes) === false || Array.isArray(record.edges) === false) {
    return {
      ok: false,
      warning: "Skipped Trace Guide: trace.json must include nodes and edges arrays.",
    };
  }

  const parsedNodes: ParsedTraceNode[] = [];
  const knownNodeIds = new Set<string>();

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

  const parsedEdges: ParsedTraceEdge[] = [];
  const seenEdgeKeys = new Set<string>();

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

function parseSingleNode(rawNode: unknown): ParsedTraceNode | null {
  if (typeof rawNode !== "object" || rawNode === null || Array.isArray(rawNode)) {
    return null;
  }

  const record = rawNode as Record<string, unknown>;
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
    type: record.type as TraceNodeType,
    kind,
    summary,
    origin,
    anchor,
  };
}

function parseSingleEdge(rawEdge: unknown): ParsedTraceEdge | null {
  if (typeof rawEdge !== "object" || rawEdge === null || Array.isArray(rawEdge)) {
    return null;
  }

  const record = rawEdge as Record<string, unknown>;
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

function buildGraphIndex(nodes: ParsedTraceNode[], edges: ParsedTraceEdge[]): GraphIndex {
  const nodeById = new Map<string, ParsedTraceNode>();
  for (const node of nodes) {
    nodeById.set(node.id, node);
  }

  const designToRequirementIds = new Map<string, Set<string>>();
  const codeToDesignIds = new Map<string, Set<string>>();
  const sourceToTestIds = new Map<string, Set<string>>();

  for (const edge of edges) {
    const fromNode = nodeById.get(edge.from);
    const toNode = nodeById.get(edge.to);
    if (fromNode === undefined || toNode === undefined) {
      continue;
    }

    const isRequirementToDesign =
      fromNode.type === "requirement" &&
      toNode.type === "design" &&
      REQUIREMENT_TO_DESIGN_RELATIONS.has(edge.relation) === true;
    if (isRequirementToDesign === true) {
      addToSetMap(designToRequirementIds, toNode.id, fromNode.id);
    }

    const isDesignToCode =
      fromNode.type === "design" && toNode.type === "code" && edge.relation === "implemented_by";
    if (isDesignToCode === true) {
      addToSetMap(codeToDesignIds, toNode.id, fromNode.id);
    }

    const isCodeToTest =
      fromNode.type === "code" && toNode.type === "test" && edge.relation === "exercised_by";
    const isSpecToTest =
      (fromNode.type === "design" || fromNode.type === "requirement") &&
      toNode.type === "test" &&
      edge.relation === "verified_by";
    if (isCodeToTest === true || isSpecToTest === true) {
      addToSetMap(sourceToTestIds, fromNode.id, toNode.id);
    }
  }

  return {
    nodeById,
    designToRequirementIds,
    codeToDesignIds,
    sourceToTestIds,
  };
}

function groupCodeNodesByAnchor(nodes: ParsedTraceNode[]): Map<string, ParsedTraceNode[]> {
  const grouped = new Map<string, ParsedTraceNode[]>();
  for (const node of nodes) {
    if (node.type !== "code") {
      continue;
    }
    if (node.anchor === "") {
      continue;
    }
    const existing = grouped.get(node.anchor);
    if (existing === undefined) {
      grouped.set(node.anchor, [node]);
    } else {
      existing.push(node);
    }
  }
  return grouped;
}

function collectLinkedDesignIds(
  codeNodes: ParsedTraceNode[],
  codeToDesignIds: Map<string, Set<string>>,
): Set<string> {
  const designIdSet = new Set<string>();
  for (const codeNode of codeNodes) {
    const incomingDesigns = codeToDesignIds.get(codeNode.id);
    if (incomingDesigns !== undefined) {
      for (const designId of incomingDesigns) {
        designIdSet.add(designId);
      }
    }
  }
  return designIdSet;
}

function collectLinkedRequirementIds(
  designIds: string[],
  designToRequirementIds: Map<string, Set<string>>,
): Set<string> {
  const requirementIdSet = new Set<string>();
  for (const designId of designIds) {
    const linkedRequirements = designToRequirementIds.get(designId);
    if (linkedRequirements !== undefined) {
      for (const requirementId of linkedRequirements) {
        requirementIdSet.add(requirementId);
      }
    }
  }
  return requirementIdSet;
}

function collectCoveringTestIds(
  codeNodes: ParsedTraceNode[],
  designIds: string[],
  requirementIds: string[],
  sourceToTestIds: Map<string, Set<string>>,
): Set<string> {
  const testIdSet = new Set<string>();

  for (const codeNode of codeNodes) {
    addAllFromMap(sourceToTestIds, codeNode.id, testIdSet);
  }
  for (const designId of designIds) {
    addAllFromMap(sourceToTestIds, designId, testIdSet);
  }
  for (const requirementId of requirementIds) {
    addAllFromMap(sourceToTestIds, requirementId, testIdSet);
  }

  return testIdSet;
}

function buildRequirementSummaries(
  requirementIds: string[],
  nodeById: Map<string, ParsedTraceNode>,
): string[] {
  const summaries: string[] = [];
  const seenSummaries = new Set<string>();

  for (const requirementId of requirementIds) {
    const requirementNode = nodeById.get(requirementId);
    if (requirementNode === undefined) {
      continue;
    }
    let summaryText = requirementNode.summary;
    if (summaryText === "") {
      summaryText = requirementNode.id;
    }
    if (seenSummaries.has(summaryText) === false) {
      seenSummaries.add(summaryText);
      summaries.push(summaryText);
    }
  }

  return summaries;
}

function buildDesignSummaries(
  designIds: string[],
  nodeById: Map<string, ParsedTraceNode>,
): SymbolDesignItem[] {
  const designs: SymbolDesignItem[] = [];

  for (const designId of designIds) {
    const designNode = nodeById.get(designId);
    if (designNode === undefined) {
      continue;
    }
    let summaryText = designNode.summary;
    if (summaryText === "") {
      summaryText = designNode.id;
    }
    designs.push({
      kind: designNode.kind,
      origin: designNode.origin,
      summary: summaryText,
    });
  }

  return designs;
}

function buildTestItems(
  testIdSet: Set<string>,
  nodeById: Map<string, ParsedTraceNode>,
): SymbolTestItem[] {
  const items: SymbolTestItem[] = [];
  const seenTestKeys = new Set<string>();

  for (const testId of testIdSet) {
    const testNode = nodeById.get(testId);
    if (testNode === undefined) {
      continue;
    }
    if (testNode.anchor === "") {
      continue;
    }
    const testKey = `${testNode.kind}:${testNode.anchor}`;
    if (seenTestKeys.has(testKey) === true) {
      continue;
    }
    seenTestKeys.add(testKey);
    items.push({
      anchor: testNode.anchor,
      kind: testNode.kind,
    });
  }

  items.sort((left, right) => {
    const leftIsAcceptance = left.kind === ACCEPTANCE_TEST_KIND;
    const rightIsAcceptance = right.kind === ACCEPTANCE_TEST_KIND;
    if (leftIsAcceptance !== rightIsAcceptance) {
      if (leftIsAcceptance === true) {
        return -1;
      }
      return 1;
    }
    return left.anchor.localeCompare(right.anchor, "en", { numeric: true });
  });

  return items;
}

function sortReadingOrder(readingOrder: ReadingOrderItem[]): void {
  readingOrder.sort((left, right) => {
    if (left.is_hotspot !== right.is_hotspot) {
      if (left.is_hotspot === true) {
        return -1;
      }
      return 1;
    }
    if (left.design_count !== right.design_count) {
      return right.design_count - left.design_count;
    }
    if (left.requirement_count !== right.requirement_count) {
      return right.requirement_count - left.requirement_count;
    }
    return left.anchor.localeCompare(right.anchor, "en", { numeric: true });
  });
}

function addToSetMap(targetMap: Map<string, Set<string>>, key: string, value: string): void {
  const existing = targetMap.get(key);
  if (existing === undefined) {
    targetMap.set(key, new Set<string>([value]));
  } else {
    existing.add(value);
  }
}

function addAllFromMap(
  sourceMap: Map<string, Set<string>>,
  key: string,
  destination: Set<string>,
): void {
  const values = sourceMap.get(key);
  if (values === undefined) {
    return;
  }
  for (const value of values) {
    destination.add(value);
  }
}

function sortTraceIds(values: Set<string>): string[] {
  const items = Array.from(values);
  items.sort((left, right) => left.localeCompare(right, "en", { numeric: true }));
  return items;
}
