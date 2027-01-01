#!/usr/bin/env node
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

export type NodeType = "requirement" | "design" | "code" | "test";
export type DesignKind = "rule" | "edge_case" | "tradeoff";
export type DesignOrigin = "design" | "build-delta";
export type TestKind = "acceptance" | "unit" | "pbt";
export type EdgeRelation =
  | "realized_by"
  | "bounded_by"
  | "constrained_by"
  | "implemented_by"
  | "verified_by"
  | "exercised_by";

export interface BuildTraceStats {
  requirements: number;
  designs: {
    rule: number;
    edge_case: number;
    tradeoff: number;
    build_delta: number;
  };
  code: number;
  tests: {
    acceptance: number;
    unit: number;
    pbt: number;
  };
  edges: number;
}

export interface UnownedCodeItem {
  id: string;
  anchor: string;
}

export interface HighFanInHotspot {
  id: string;
  anchor: string;
  designIds: string[];
  requirementIds: string[];
}

export interface BuildDeltaItem {
  id: string;
  kind: DesignKind;
  summary: string;
}

export interface BuildTraceAudit {
  acceptanceGaps: string[];
  edgeCaseGaps: string[];
  unownedCode: UnownedCodeItem[];
  highFanInHotspots: HighFanInHotspot[];
  buildDeltas: BuildDeltaItem[];
}

export interface BuildTraceAuditSuccess {
  ok: true;
  stats: BuildTraceStats;
  audit: BuildTraceAudit;
}

export interface BuildTraceAuditFailure {
  ok: false;
  errors: string[];
}

export type BuildTraceAuditResult = BuildTraceAuditSuccess | BuildTraceAuditFailure;

export interface ValidateBuildTraceOptions {
  designTrace?: unknown;
  projectRoot?: string;
  designTracePath?: string;
}

interface ParsedNode {
  id: string;
  type: NodeType;
  kind: string;
  summary: string;
  origin: DesignOrigin | null;
  anchor: string | null;
}

interface ParsedEdge {
  from: string;
  to: string;
  relation: EdgeRelation;
}

const SUPPORTED_SCHEMA_VERSION = 1;
const HIGH_FAN_IN_THRESHOLD = 2;
const MAX_HIGH_FAN_IN_HOTSPOTS = 3;
const MAX_SUGGESTED_IDS = 5;
const DESIGN_KINDS = new Set<string>(["rule", "edge_case", "tradeoff"]);
const DESIGN_ORIGINS = new Set<string>(["design", "build-delta"]);
const TEST_KINDS = new Set<string>(["acceptance", "unit", "pbt"]);
const ALL_RELATION_LIST: EdgeRelation[] = [
  "realized_by",
  "bounded_by",
  "constrained_by",
  "implemented_by",
  "verified_by",
  "exercised_by",
];
const ALL_RELATIONS = new Set<string>(ALL_RELATION_LIST);
const RELATION_TOPOLOGY_SUMMARY: Record<EdgeRelation, string> = {
  realized_by: "requirement (business) -> design (rule)",
  bounded_by: "requirement (business) -> design (edge_case)",
  constrained_by: "requirement (business) -> design (tradeoff)",
  implemented_by: "design (rule | edge_case) -> code (symbol)",
  verified_by:
    "requirement (business) -> test (acceptance), design (edge_case) -> test, or design (rule) -> test (unit | pbt)",
  exercised_by: "code (symbol) -> test (unit | pbt)",
};
const ACCEPTANCE_TRAVERSAL_RELATIONS = new Set<EdgeRelation>([
  "realized_by",
  "bounded_by",
  "constrained_by",
  "verified_by",
]);
const REQUIREMENT_TO_DESIGN_RELATIONS = new Set<EdgeRelation>([
  "realized_by",
  "bounded_by",
  "constrained_by",
]);

export function validateBuildTrace(
  input: unknown,
  options?: ValidateBuildTraceOptions,
): BuildTraceAuditResult {
  const errors: string[] = [];

  if (isPlainObject(input) === false) {
    return { ok: false, errors: ["Trace root must be a JSON object."] };
  }

  if (input.schemaVersion !== SUPPORTED_SCHEMA_VERSION) {
    errors.push(
      `Unsupported or missing schemaVersion (expected 1, got ${JSON.stringify(input.schemaVersion)}).`,
    );
  }

  const sliceName = extractNonEmptyString(input.slice);
  if (sliceName === null) {
    errors.push('Field "slice" must be a non-empty string.');
  }

  if (Array.isArray(input.nodes) === false) {
    errors.push('Field "nodes" must be an array.');
  }

  if (Array.isArray(input.edges) === false) {
    errors.push('Field "edges" must be an array.');
  }

  if (Array.isArray(input.nodes) === false || Array.isArray(input.edges) === false) {
    return { ok: false, errors };
  }

  const { nodeMap, stats } = parseAndValidateNodes(input.nodes, errors);

  if (stats.requirements === 0) {
    errors.push('Trace graph must contain at least one "requirement" node.');
  }

  const validEdges = parseAndValidateEdges(input.edges, nodeMap, errors);
  stats.edges = input.edges.length;

  if (options !== undefined && options.designTrace !== undefined) {
    validateRequirementImmutability(options.designTrace, sliceName, nodeMap, errors);
  }

  if (
    options !== undefined &&
    typeof options.projectRoot === "string" &&
    options.projectRoot.length > 0
  ) {
    if (typeof options.designTracePath === "string" && sliceName !== null) {
      verifyDesignTraceShaLock(options.projectRoot, options.designTracePath, sliceName, errors);
    }
    verifyNodeAnchorsOnDisk(options.projectRoot, input.nodes, errors);
  }

  const audit = computeAuditMetrics(nodeMap, validEdges, errors);

  if (errors.length > 0) {
    return { ok: false, errors };
  }

  return {
    ok: true,
    stats,
    audit,
  };
}

export function renderBuildTraceMarkdown(result: BuildTraceAuditSuccess): string {
  const lines: string[] = [];
  lines.push("### 确定性图审计（Deterministic Graph Audit）");
  lines.push("");
  lines.push("| 检查项 | 状态 | 说明 |");
  lines.push("| --- | --- | --- |");

  const acceptanceGapCount = result.audit.acceptanceGaps.length;
  const edgeCaseGapCount = result.audit.edgeCaseGaps.length;
  if (acceptanceGapCount === 0 && edgeCaseGapCount === 0) {
    lines.push("| 测试覆盖缺口 | ✅ 全部覆盖 | 0 个需求缺验收测试，0 个边界缺测试 |");
  } else {
    lines.push(
      `| 测试覆盖缺口 | ❌ 有缺口 | ${acceptanceGapCount} 个需求缺验收测试，${edgeCaseGapCount} 个边界缺测试 |`,
    );
  }

  const unownedCount = result.audit.unownedCode.length;
  if (unownedCount === 0) {
    lines.push("| 未关联设计的代码 | ✅ 无 | 所有新增/修改代码均已关联设计规则 |");
  } else {
    lines.push(
      `| 未关联设计的代码 | ⚠️ 发现 ${unownedCount} 处 | 请确认是否存在超出设计范围的改动（详见下表） |`,
    );
  }

  const deltaCount = result.audit.buildDeltas.length;
  if (deltaCount === 0) {
    lines.push("| 实现期设计调整 | ✅ 无 | 未在实现期新增设计微调 |");
  } else {
    lines.push(
      `| 实现期设计调整 | ℹ️ 发现 ${deltaCount} 处 | 实现期新增 ${deltaCount} 处设计微调（详见下表） |`,
    );
  }

  if (result.audit.highFanInHotspots.length > 0) {
    lines.push("");
    lines.push("#### 重点审阅代码");
    lines.push("");
    lines.push("> 以下代码被多条设计规则共同依赖，改一处影响面最大，建议优先审阅。");
    lines.push("");
    lines.push("| 符号与位置 | 影响范围 |");
    lines.push("| --- | --- |");
    for (const hotspot of result.audit.highFanInHotspots) {
      const scopeText = `${hotspot.designIds.length} 条设计 / ${hotspot.requirementIds.length} 项需求`;
      lines.push(`| \`${hotspot.id}\` (\`${hotspot.anchor}\`) | ${scopeText} |`);
    }
  }

  if (result.audit.unownedCode.length > 0) {
    lines.push("");
    lines.push("#### 未关联设计的代码");
    lines.push("");
    lines.push("> 以下代码没有任何设计规则指向，请确认是否属于范围蔓延或遗漏映射。");
    lines.push("");
    lines.push("| 符号与位置 | 说明 |");
    lines.push("| --- | --- |");
    for (const item of result.audit.unownedCode) {
      lines.push(`| \`${item.id}\` (\`${item.anchor}\`) | 未关联任何设计规则 |`);
    }
  }

  if (result.audit.buildDeltas.length > 0) {
    lines.push("");
    lines.push("#### 实现期设计调整");
    lines.push("");
    lines.push("| 节点 | 类型 | 调整说明 |");
    lines.push("| --- | --- | --- |");
    for (const delta of result.audit.buildDeltas) {
      lines.push(`| \`${delta.id}\` | \`${delta.kind}\` | ${delta.summary} |`);
    }
  }

  return lines.join("\n");
}

function parseAndValidateNodes(
  rawNodes: unknown[],
  errors: string[],
): { nodeMap: Map<string, ParsedNode>; stats: BuildTraceStats } {
  const nodeMap = new Map<string, ParsedNode>();
  const stats: BuildTraceStats = {
    requirements: 0,
    designs: { rule: 0, edge_case: 0, tradeoff: 0, build_delta: 0 },
    code: 0,
    tests: { acceptance: 0, unit: 0, pbt: 0 },
    edges: 0,
  };

  for (let index = 0; index < rawNodes.length; index += 1) {
    const raw = rawNodes[index];
    if (isPlainObject(raw) === false) {
      errors.push(`nodes[${index}] must be a JSON object.`);
      continue;
    }

    const id = extractNonEmptyString(raw.id);
    let label = `nodes[${index}]`;
    if (id !== null) {
      label = `Node "${id}"`;
    }

    let hasUniqueId = true;
    if (id === null) {
      errors.push(`nodes[${index}] is missing a non-empty string "id".`);
      hasUniqueId = false;
    } else if (nodeMap.has(id) === true) {
      errors.push(`Duplicate node id "${id}".`);
      hasUniqueId = false;
    }

    const nodeType = raw.type;
    if (nodeType === "requirement") {
      validateRequirementNode(raw, id, label, hasUniqueId, nodeMap, stats, errors);
    } else if (nodeType === "design") {
      validateDesignNode(raw, id, label, hasUniqueId, nodeMap, stats, errors);
    } else if (nodeType === "code") {
      validateCodeNode(raw, id, label, hasUniqueId, nodeMap, stats, errors);
    } else if (nodeType === "test") {
      validateTestNode(raw, id, label, hasUniqueId, nodeMap, stats, errors);
    } else {
      errors.push(
        `${label} has invalid type ${JSON.stringify(nodeType)} (expected "requirement", "design", "code", or "test").`,
      );
    }
  }

  return { nodeMap, stats };
}

function validateRequirementNode(
  raw: Record<string, unknown>,
  id: string | null,
  label: string,
  hasUniqueId: boolean,
  nodeMap: Map<string, ParsedNode>,
  stats: BuildTraceStats,
  errors: string[],
): void {
  let isNodeValid = true;
  const summary = extractNonEmptyString(raw.summary);
  if (summary === null) {
    errors.push(`${label} is missing a non-empty string "summary".`);
    isNodeValid = false;
  }
  if (raw.kind !== "business") {
    errors.push(
      `${label} has invalid kind ${JSON.stringify(raw.kind)} for type "requirement" (expected "business").`,
    );
    isNodeValid = false;
  }

  if (isNodeValid === true && hasUniqueId === true && id !== null && summary !== null) {
    nodeMap.set(id, {
      id,
      type: "requirement",
      kind: "business",
      summary,
      origin: null,
      anchor: null,
    });
    stats.requirements += 1;
  }
}

function validateDesignNode(
  raw: Record<string, unknown>,
  id: string | null,
  label: string,
  hasUniqueId: boolean,
  nodeMap: Map<string, ParsedNode>,
  stats: BuildTraceStats,
  errors: string[],
): void {
  let isNodeValid = true;
  const summary = extractNonEmptyString(raw.summary);
  if (summary === null) {
    errors.push(`${label} is missing a non-empty string "summary".`);
    isNodeValid = false;
  }

  const isKindValid = typeof raw.kind === "string" && DESIGN_KINDS.has(raw.kind) === true;
  if (isKindValid === false) {
    errors.push(
      `${label} has invalid kind ${JSON.stringify(raw.kind)} for type "design" (expected "rule", "edge_case", or "tradeoff").`,
    );
    isNodeValid = false;
  }

  const isOriginValid = typeof raw.origin === "string" && DESIGN_ORIGINS.has(raw.origin) === true;
  if (isOriginValid === false) {
    errors.push(
      `${label} has invalid origin ${JSON.stringify(raw.origin)} (expected "design" or "build-delta").`,
    );
    isNodeValid = false;
  }

  if (isNodeValid === true && hasUniqueId === true && id !== null && summary !== null) {
    const designKind = raw.kind as DesignKind;
    const designOrigin = raw.origin as DesignOrigin;
    nodeMap.set(id, {
      id,
      type: "design",
      kind: designKind,
      summary,
      origin: designOrigin,
      anchor: null,
    });
    stats.designs[designKind] += 1;
    if (designOrigin === "build-delta") {
      stats.designs.build_delta += 1;
    }
  }
}

function validateCodeNode(
  raw: Record<string, unknown>,
  id: string | null,
  label: string,
  hasUniqueId: boolean,
  nodeMap: Map<string, ParsedNode>,
  stats: BuildTraceStats,
  errors: string[],
): void {
  let isNodeValid = true;
  if (raw.kind !== "symbol") {
    errors.push(
      `${label} has invalid kind ${JSON.stringify(raw.kind)} for type "code" (expected "symbol").`,
    );
    isNodeValid = false;
  }

  const anchor = extractValidAnchor(raw.anchor);
  if (anchor === null) {
    errors.push(
      `${label} has invalid or missing "anchor" (got ${JSON.stringify(raw.anchor)}; expected "file#symbol" with non-empty file and symbol). Fix: set "anchor" to "<relative/file/path>#<symbolName>", e.g. "src/module.ts#exportedFunction".`,
    );
    isNodeValid = false;
  }

  const summary = validateOptionalSummary(raw.summary, label, errors);
  validateOptionalLines(raw.lines, label, errors);

  if (isNodeValid === true && hasUniqueId === true && id !== null && anchor !== null) {
    nodeMap.set(id, {
      id,
      type: "code",
      kind: "symbol",
      summary,
      origin: null,
      anchor,
    });
    stats.code += 1;
  }
}

function validateTestNode(
  raw: Record<string, unknown>,
  id: string | null,
  label: string,
  hasUniqueId: boolean,
  nodeMap: Map<string, ParsedNode>,
  stats: BuildTraceStats,
  errors: string[],
): void {
  let isNodeValid = true;
  const isKindValid = typeof raw.kind === "string" && TEST_KINDS.has(raw.kind) === true;
  if (isKindValid === false) {
    errors.push(
      `${label} has invalid kind ${JSON.stringify(raw.kind)} for type "test" (expected "acceptance", "unit", or "pbt").`,
    );
    isNodeValid = false;
  }

  const anchor = extractValidAnchor(raw.anchor);
  if (anchor === null) {
    errors.push(
      `${label} has invalid or missing "anchor" (got ${JSON.stringify(raw.anchor)}; expected "file#testName" with non-empty file and test name). Fix: set "anchor" to "<relative/test/path>#<testCaseName>", e.g. "test/module.test.ts#handles happy path".`,
    );
    isNodeValid = false;
  }

  const summary = validateOptionalSummary(raw.summary, label, errors);

  if (isNodeValid === true && hasUniqueId === true && id !== null && anchor !== null) {
    const testKind = raw.kind as TestKind;
    nodeMap.set(id, {
      id,
      type: "test",
      kind: testKind,
      summary,
      origin: null,
      anchor,
    });
    stats.tests[testKind] += 1;
  }
}

function parseAndValidateEdges(
  rawEdges: unknown[],
  nodeMap: Map<string, ParsedNode>,
  errors: string[],
): ParsedEdge[] {
  const validEdges: ParsedEdge[] = [];
  const seenEdgeKeys = new Set<string>();

  for (let index = 0; index < rawEdges.length; index += 1) {
    const raw = rawEdges[index];
    if (isPlainObject(raw) === false) {
      errors.push(`edges[${index}] must be a JSON object.`);
      continue;
    }

    const from = extractNonEmptyString(raw.from);
    const to = extractNonEmptyString(raw.to);
    const relation = extractNonEmptyString(raw.relation);

    if (from === null || to === null || relation === null) {
      errors.push(
        `edges[${index}] must have non-empty string fields "from", "to", and "relation".`,
      );
      continue;
    }

    const fromNode = nodeMap.get(from);
    const toNode = nodeMap.get(to);

    if (fromNode === undefined) {
      errors.push(
        `edges[${index}] has dangling "from" reference "${from}". Fix: define node "${from}" in "nodes" (or check if "${from}" was skipped due to a node error above), or fix the "from" id.`,
      );
    }
    if (toNode === undefined) {
      errors.push(
        `edges[${index}] has dangling "to" reference "${to}". Fix: define node "${to}" in "nodes" (or check if "${to}" was skipped due to a node error above), or fix the "to" id.`,
      );
    }

    if (ALL_RELATIONS.has(relation) === false) {
      const unknownError = formatUnknownRelationError(index, from, to, relation, fromNode, toNode);
      errors.push(unknownError);
      continue;
    }

    if (fromNode === undefined || toNode === undefined) {
      continue;
    }

    const typedRelation = relation as EdgeRelation;
    const isTopologyValid = isEdgeTopologyAllowed(fromNode, toNode, typedRelation);
    if (isTopologyValid === false) {
      const topologyError = formatTopologyViolationError(index, fromNode, toNode, typedRelation);
      errors.push(topologyError);
      continue;
    }

    const edgeKey = `${from}\0${to}\0${typedRelation}`;
    if (seenEdgeKeys.has(edgeKey) === true) {
      errors.push(`Duplicate edge (${from} --${typedRelation}--> ${to}).`);
      continue;
    }

    seenEdgeKeys.add(edgeKey);
    validEdges.push({ from, to, relation: typedRelation });
  }

  return validEdges;
}

function isEdgeTopologyAllowed(
  fromNode: ParsedNode,
  toNode: ParsedNode,
  relation: EdgeRelation,
): boolean {
  if (relation === "realized_by") {
    return fromNode.type === "requirement" && toNode.type === "design" && toNode.kind === "rule";
  }
  if (relation === "bounded_by") {
    return (
      fromNode.type === "requirement" && toNode.type === "design" && toNode.kind === "edge_case"
    );
  }
  if (relation === "constrained_by") {
    return (
      fromNode.type === "requirement" && toNode.type === "design" && toNode.kind === "tradeoff"
    );
  }
  if (relation === "implemented_by") {
    const isAllowedDesign =
      fromNode.type === "design" && (fromNode.kind === "rule" || fromNode.kind === "edge_case");
    return isAllowedDesign === true && toNode.type === "code";
  }
  if (relation === "verified_by") {
    if (fromNode.type === "requirement") {
      return toNode.type === "test" && toNode.kind === "acceptance";
    }
    if (fromNode.type === "design" && fromNode.kind === "edge_case") {
      return toNode.type === "test";
    }
    if (fromNode.type === "design" && fromNode.kind === "rule") {
      return toNode.type === "test" && (toNode.kind === "unit" || toNode.kind === "pbt");
    }
    return false;
  }
  if (relation === "exercised_by") {
    return (
      fromNode.type === "code" &&
      toNode.type === "test" &&
      (toNode.kind === "unit" || toNode.kind === "pbt")
    );
  }
  return false;
}

function formatEdgeJson(from: string, to: string, relation: EdgeRelation): string {
  return `{ "from": "${from}", "to": "${to}", "relation": "${relation}" }`;
}

function findAllowedRelations(fromNode: ParsedNode, toNode: ParsedNode): EdgeRelation[] {
  const allowed: EdgeRelation[] = [];
  for (const candidateRelation of ALL_RELATION_LIST) {
    if (isEdgeTopologyAllowed(fromNode, toNode, candidateRelation) === true) {
      allowed.push(candidateRelation);
    }
  }
  return allowed;
}

function formatUnknownRelationError(
  index: number,
  from: string,
  to: string,
  relation: string,
  fromNode: ParsedNode | undefined,
  toNode: ParsedNode | undefined,
): string {
  const validList = ALL_RELATION_LIST.join(", ");
  if (fromNode !== undefined && toNode !== undefined) {
    const forwardMatches = findAllowedRelations(fromNode, toNode);
    if (forwardMatches.length > 0) {
      const recommended = forwardMatches[0];
      const edgeJson = formatEdgeJson(from, to, recommended);
      return `edges[${index}] has unknown relation "${relation}". Fix: use "${recommended}" (${edgeJson}). Valid relations: ${validList}.`;
    }

    const reversedMatches = findAllowedRelations(toNode, fromNode);
    if (reversedMatches.length > 0) {
      const recommended = reversedMatches[0];
      const edgeJson = formatEdgeJson(to, from, recommended);
      return `edges[${index}] has unknown relation "${relation}". Fix: reverse edge direction and use "${recommended}" (${edgeJson}). Valid relations: ${validList}.`;
    }
  }
  return `edges[${index}] has unknown relation "${relation}". Fix: use one of the valid relations: ${validList}.`;
}

function formatTopologyViolationError(
  index: number,
  fromNode: ParsedNode,
  toNode: ParsedNode,
  relation: EdgeRelation,
): string {
  const allowedSummary = RELATION_TOPOLOGY_SUMMARY[relation];
  const prefix = `edges[${index}] (${fromNode.id} --${relation}--> ${toNode.id}) violates topology for ${fromNode.type} (${fromNode.kind}) -> ${toNode.type} (${toNode.kind}). Allowed for "${relation}": ${allowedSummary}.`;

  if (isEdgeTopologyAllowed(toNode, fromNode, relation) === true) {
    const reversedJson = formatEdgeJson(toNode.id, fromNode.id, relation);
    return `${prefix} Fix: reverse edge direction to ${reversedJson}.`;
  }

  const sameDirectionRelations = findAllowedRelations(fromNode, toNode);
  if (sameDirectionRelations.length > 0) {
    const recommended = sameDirectionRelations[0];
    const fixedJson = formatEdgeJson(fromNode.id, toNode.id, recommended);
    return `${prefix} Fix: change relation to "${recommended}" (${fixedJson}).`;
  }

  const reversedRelations = findAllowedRelations(toNode, fromNode);
  if (reversedRelations.length > 0) {
    const recommended = reversedRelations[0];
    const fixedJson = formatEdgeJson(toNode.id, fromNode.id, recommended);
    return `${prefix} Fix: reverse edge direction and change relation to "${recommended}" (${fixedJson}).`;
  }

  if (
    fromNode.type === "requirement" &&
    relation === "verified_by" &&
    toNode.type === "test" &&
    toNode.kind !== "acceptance"
  ) {
    return `${prefix} Fix: requirement verified_by edges require a test with kind "acceptance" — change "${toNode.id}" kind to "acceptance" or link "${fromNode.id}" to an acceptance test.`;
  }

  if (
    fromNode.type === "design" &&
    fromNode.kind === "rule" &&
    relation === "verified_by" &&
    toNode.type === "test" &&
    toNode.kind === "acceptance"
  ) {
    return `${prefix} Fix: design (rule) verified_by edges only allow "unit" or "pbt" tests — link "${fromNode.id}" to a unit/pbt test, or link the parent requirement to "${toNode.id}".`;
  }

  if (
    fromNode.type === "design" &&
    fromNode.kind === "tradeoff" &&
    (relation === "implemented_by" || relation === "verified_by")
  ) {
    return `${prefix} Fix: design (tradeoff) nodes cannot have outgoing "${relation}" edges (only incoming "constrained_by" from a requirement) — remove this edge or change "${fromNode.id}" kind to "rule" or "edge_case".`;
  }

  return `${prefix} Fix: remove this edge, or adjust the "type"/"kind" of "${fromNode.id}" and "${toNode.id}" to match the allowed topology above.`;
}

function validateRequirementImmutability(
  designTrace: unknown,
  currentSlice: string | null,
  currentNodes: Map<string, ParsedNode>,
  errors: string[],
): void {
  if (isPlainObject(designTrace) === false) {
    errors.push("--design-trace root must be a JSON object.");
    return;
  }

  if (designTrace.schemaVersion !== SUPPORTED_SCHEMA_VERSION) {
    errors.push(
      `--design-trace has unsupported schemaVersion (expected 1, got ${JSON.stringify(designTrace.schemaVersion)}).`,
    );
  }

  const baselineSlice = extractNonEmptyString(designTrace.slice);
  if (baselineSlice === null) {
    errors.push('--design-trace is missing a non-empty string "slice".');
  } else if (currentSlice !== null && baselineSlice !== currentSlice) {
    errors.push(
      `Slice mismatch: current trace has slice "${currentSlice}", but --design-trace has "${baselineSlice}".`,
    );
  }

  if (Array.isArray(designTrace.nodes) === false) {
    errors.push('--design-trace field "nodes" must be an array.');
    return;
  }

  const baselineRequirements = new Map<string, { kind: string; summary: string }>();
  for (const rawNode of designTrace.nodes) {
    if (isPlainObject(rawNode) === false) {
      continue;
    }
    if (rawNode.type !== "requirement") {
      continue;
    }
    const id = extractNonEmptyString(rawNode.id);
    const kind = extractNonEmptyString(rawNode.kind);
    const summary = extractNonEmptyString(rawNode.summary);
    if (id !== null && kind !== null && summary !== null) {
      baselineRequirements.set(id, { kind, summary });
    }
  }

  for (const [reqId, baselineReq] of baselineRequirements.entries()) {
    const currentNode = currentNodes.get(reqId);
    if (currentNode === undefined || currentNode.type !== "requirement") {
      errors.push(
        `Requirement "${reqId}" from --design-trace was deleted or changed type. Fix: restore the exact requirement node "${reqId}" (type "requirement", kind ${JSON.stringify(baselineReq.kind)}, summary ${JSON.stringify(baselineReq.summary)}) from the locked design trace.`,
      );
      continue;
    }
    if (currentNode.kind !== baselineReq.kind || currentNode.summary !== baselineReq.summary) {
      errors.push(
        `Requirement "${reqId}" was modified compared to --design-trace. Fix: restore "${reqId}" to its locked baseline (kind ${JSON.stringify(baselineReq.kind)}, summary ${JSON.stringify(baselineReq.summary)}) — requirements are immutable after design lock.`,
      );
    }
  }

  for (const currentNode of currentNodes.values()) {
    if (currentNode.type !== "requirement") {
      continue;
    }
    if (baselineRequirements.has(currentNode.id) === false) {
      errors.push(
        `Requirement "${currentNode.id}" was added after design lock (not present in --design-trace). Fix: remove requirement "${currentNode.id}", or represent a build-phase adjustment as a "design" node with origin "build-delta".`,
      );
    }
  }
}

function computeAuditMetrics(
  nodeMap: Map<string, ParsedNode>,
  validEdges: ParsedEdge[],
  errors: string[],
): BuildTraceAudit {
  const outgoingByNode = new Map<string, ParsedEdge[]>();
  const incomingDesignsByCode = new Map<string, Set<string>>();
  const incomingRequirementsByDesign = new Map<string, Set<string>>();

  for (const edge of validEdges) {
    let list = outgoingByNode.get(edge.from);
    if (list === undefined) {
      list = [];
      outgoingByNode.set(edge.from, list);
    }
    list.push(edge);

    if (edge.relation === "implemented_by") {
      let designSet = incomingDesignsByCode.get(edge.to);
      if (designSet === undefined) {
        designSet = new Set<string>();
        incomingDesignsByCode.set(edge.to, designSet);
      }
      designSet.add(edge.from);
    }

    if (REQUIREMENT_TO_DESIGN_RELATIONS.has(edge.relation) === true) {
      let reqSet = incomingRequirementsByDesign.get(edge.to);
      if (reqSet === undefined) {
        reqSet = new Set<string>();
        incomingRequirementsByDesign.set(edge.to, reqSet);
      }
      reqSet.add(edge.from);
    }
  }

  const acceptanceTestIds: string[] = [];
  const allTestIds: string[] = [];
  for (const node of nodeMap.values()) {
    if (node.type === "test") {
      allTestIds.push(node.id);
      if (node.kind === "acceptance") {
        acceptanceTestIds.push(node.id);
      }
    }
  }

  const acceptanceGaps: string[] = [];
  const edgeCaseGaps: string[] = [];
  const unownedCode: UnownedCodeItem[] = [];
  const hotspotCandidates: HighFanInHotspot[] = [];
  const buildDeltas: BuildDeltaItem[] = [];
  let ownedCodeCount = 0;

  for (const node of nodeMap.values()) {
    if (node.type === "requirement") {
      const hasAcceptance = canReachAcceptanceTest(node.id, nodeMap, outgoingByNode);
      if (hasAcceptance === false) {
        acceptanceGaps.push(node.id);
        const candidateHint = formatCandidateTestHint(
          acceptanceTestIds,
          "Available acceptance tests",
          'No acceptance test nodes exist yet — add a node with type "test" and kind "acceptance" first.',
        );
        errors.push(
          `Acceptance coverage gap: Requirement "${node.id}" has no direct or indirect path to any acceptance test. Fix: add { "from": "${node.id}", "to": "<AT_ID>", "relation": "verified_by" } (or link an edge_case via bounded_by -> verified_by). ${candidateHint}`,
        );
      }
    } else if (node.type === "design") {
      if (node.origin === "build-delta") {
        buildDeltas.push({
          id: node.id,
          kind: node.kind as DesignKind,
          summary: node.summary,
        });
      }
      if (node.kind === "edge_case") {
        const hasDirectTest = hasDirectVerifiedByTest(node.id, nodeMap, outgoingByNode);
        if (hasDirectTest === false) {
          edgeCaseGaps.push(node.id);
          const candidateHint = formatCandidateTestHint(
            allTestIds,
            "Available tests",
            'No test nodes exist yet — add a node with type "test" first.',
          );
          errors.push(
            `Edge case coverage gap: Design edge_case "${node.id}" has no verified_by edge to any test. Fix: add a direct edge { "from": "${node.id}", "to": "<TEST_ID>", "relation": "verified_by" } (indirect coverage via code does not count). ${candidateHint}`,
          );
        }
      }
    } else if (node.type === "code" && node.anchor !== null) {
      const designSet = incomingDesignsByCode.get(node.id);
      if (designSet === undefined || designSet.size === 0) {
        unownedCode.push({ id: node.id, anchor: node.anchor });
      } else {
        ownedCodeCount += 1;
        const designIds = Array.from(designSet).sort();
        const requirementSet = new Set<string>();
        for (const designId of designIds) {
          const linkedReqs = incomingRequirementsByDesign.get(designId);
          if (linkedReqs !== undefined) {
            for (const reqId of linkedReqs) {
              requirementSet.add(reqId);
            }
          }
        }
        const requirementIds = Array.from(requirementSet).sort();
        if (
          designIds.length >= HIGH_FAN_IN_THRESHOLD ||
          requirementIds.length >= HIGH_FAN_IN_THRESHOLD
        ) {
          hotspotCandidates.push({
            id: node.id,
            anchor: node.anchor,
            designIds,
            requirementIds,
          });
        }
      }
    }
  }

  hotspotCandidates.sort((a, b) => {
    if (b.designIds.length !== a.designIds.length) {
      return b.designIds.length - a.designIds.length;
    }
    if (b.requirementIds.length !== a.requirementIds.length) {
      return b.requirementIds.length - a.requirementIds.length;
    }
    return a.id.localeCompare(b.id, "en", { numeric: true });
  });

  let highFanInHotspots: HighFanInHotspot[] = [];
  if (hotspotCandidates.length === 1) {
    highFanInHotspots = hotspotCandidates;
  } else if (hotspotCandidates.length > 1) {
    const first = hotspotCandidates[0];
    const allSameScore = hotspotCandidates.every(
      (item) =>
        item.designIds.length === first.designIds.length &&
        item.requirementIds.length === first.requirementIds.length,
    );
    const hasNoStandout =
      allSameScore &&
      (hotspotCandidates.length === ownedCodeCount ||
        hotspotCandidates.length > MAX_HIGH_FAN_IN_HOTSPOTS);
    if (hasNoStandout === false) {
      highFanInHotspots = hotspotCandidates.slice(0, MAX_HIGH_FAN_IN_HOTSPOTS);
    }
  }

  return {
    acceptanceGaps,
    edgeCaseGaps,
    unownedCode,
    highFanInHotspots,
    buildDeltas,
  };
}

function canReachAcceptanceTest(
  requirementId: string,
  nodeMap: Map<string, ParsedNode>,
  outgoingByNode: Map<string, ParsedEdge[]>,
): boolean {
  const visited = new Set<string>([requirementId]);
  const queue: string[] = [requirementId];

  while (queue.length > 0) {
    const currentId = queue.shift();
    if (currentId === undefined) {
      continue;
    }

    const outgoing = outgoingByNode.get(currentId);
    if (outgoing === undefined) {
      continue;
    }

    for (const edge of outgoing) {
      if (ACCEPTANCE_TRAVERSAL_RELATIONS.has(edge.relation) === false) {
        continue;
      }
      const targetNode = nodeMap.get(edge.to);
      if (targetNode === undefined) {
        continue;
      }
      if (targetNode.type === "test" && targetNode.kind === "acceptance") {
        return true;
      }
      if (visited.has(targetNode.id) === false) {
        visited.add(targetNode.id);
        queue.push(targetNode.id);
      }
    }
  }

  return false;
}

function hasDirectVerifiedByTest(
  designId: string,
  nodeMap: Map<string, ParsedNode>,
  outgoingByNode: Map<string, ParsedEdge[]>,
): boolean {
  const outgoing = outgoingByNode.get(designId);
  if (outgoing === undefined) {
    return false;
  }

  for (const edge of outgoing) {
    if (edge.relation !== "verified_by") {
      continue;
    }
    const targetNode = nodeMap.get(edge.to);
    if (targetNode !== undefined && targetNode.type === "test") {
      return true;
    }
  }

  return false;
}

function formatCandidateTestHint(candidateIds: string[], label: string, emptyHint: string): string {
  if (candidateIds.length === 0) {
    return emptyHint;
  }
  if (candidateIds.length <= MAX_SUGGESTED_IDS) {
    return `${label}: ${candidateIds.join(", ")}.`;
  }
  const shownIds = candidateIds.slice(0, MAX_SUGGESTED_IDS).join(", ");
  const remainingCount = candidateIds.length - MAX_SUGGESTED_IDS;
  return `${label}: ${shownIds} ... (+${remainingCount} more).`;
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && Array.isArray(value) === false;
}

function extractNonEmptyString(value: unknown): string | null {
  if (typeof value !== "string") {
    return null;
  }
  const trimmed = value.trim();
  if (trimmed.length === 0) {
    return null;
  }
  return trimmed;
}

function extractValidAnchor(value: unknown): string | null {
  const text = extractNonEmptyString(value);
  if (text === null) {
    return null;
  }
  const hashIndex = text.indexOf("#");
  if (hashIndex <= 0 || hashIndex === text.length - 1) {
    return null;
  }
  const filePart = text.slice(0, hashIndex).trim();
  const symbolPart = text.slice(hashIndex + 1).trim();
  if (filePart.length === 0 || symbolPart.length === 0) {
    return null;
  }
  return text;
}

function validateOptionalSummary(value: unknown, label: string, errors: string[]): string {
  if (value === undefined) {
    return "";
  }
  const parsed = extractNonEmptyString(value);
  if (parsed === null) {
    errors.push(`${label} field "summary" must be a non-empty string when provided.`);
    return "";
  }
  return parsed;
}

function validateOptionalLines(value: unknown, label: string, errors: string[]): void {
  if (value === undefined) {
    return;
  }
  if (extractNonEmptyString(value) !== null) {
    return;
  }
  if (
    Array.isArray(value) === true &&
    value.length === 2 &&
    Number.isInteger(value[0]) === true &&
    Number.isInteger(value[1]) === true &&
    value[0] > 0 &&
    value[1] >= value[0]
  ) {
    return;
  }
  if (
    isPlainObject(value) === true &&
    Number.isInteger(value.start) === true &&
    Number.isInteger(value.end) === true &&
    (value.start as number) > 0 &&
    (value.end as number) >= (value.start as number)
  ) {
    return;
  }
  errors.push(
    `${label} field "lines" must be a non-empty string, [start, end] positive integer tuple, or { start, end } object.`,
  );
}

function readJsonStrict(filePath: string): unknown {
  const bytes = fs.readFileSync(filePath);
  const text = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  return JSON.parse(text);
}

function deriveProjectRootFromTracePath(filePath: string): string | undefined {
  let resolved: string;
  try {
    resolved = fs.realpathSync(path.resolve(filePath));
  } catch {
    resolved = path.resolve(filePath);
  }
  const normalized = resolved.split(path.sep).join("/");
  const match = /^(.*)\/\.cw\/slices\/[^/]+\/[^/]+$/.exec(normalized);
  if (!match || !match[1]) {
    return undefined;
  }
  return match[1].split("/").join(path.sep);
}

function verifyDesignTraceShaLock(
  projectRoot: string,
  designTracePath: string,
  sliceId: string,
  errors: string[],
): void {
  const statePath = path.join(projectRoot, ".cw", "state.json");
  if (!fs.existsSync(statePath)) {
    return;
  }
  let lockedHash: unknown;
  try {
    const parsedState = JSON.parse(fs.readFileSync(statePath, "utf8")) as {
      slices?: Record<string, { design?: { trace_sha256?: unknown } }>;
    };
    lockedHash = parsedState.slices?.[sliceId]?.design?.trace_sha256;
  } catch {
    return;
  }
  if (typeof lockedHash !== "string" || lockedHash.length === 0) {
    return;
  }
  try {
    const rawBytes = fs.readFileSync(designTracePath);
    const actualHash = crypto.createHash("sha256").update(rawBytes).digest("hex");
    if (actualHash !== lockedHash) {
      errors.push(
        `Design trace tampering detected for slice "${sliceId}": "${designTracePath}" SHA-256 (${actualHash.slice(0, 12)}...) does not match locked approval (${lockedHash.slice(0, 12)}...).`,
      );
    }
  } catch (error) {
    const detail = error instanceof Error ? error.message : String(error);
    errors.push(`Cannot verify design trace lock for "${designTracePath}": ${detail}`);
  }
}

function verifyNodeAnchorsOnDisk(projectRoot: string, rawNodes: unknown[], errors: string[]): void {
  const fileCache = new Map<string, string | null>();

  for (const raw of rawNodes) {
    if (!isPlainObject(raw)) continue;
    if (raw.type !== "code" && raw.type !== "test") continue;
    const anchor = extractValidAnchor(raw.anchor);
    if (anchor === null) continue;
    const label = typeof raw.id === "string" ? `Node "${raw.id}"` : `Node (${raw.type})`;

    const hashIdx = anchor.indexOf("#");
    const relFile = anchor.slice(0, hashIdx);
    const targetName = anchor.slice(hashIdx + 1);
    const absPath = path.resolve(projectRoot, relFile);

    let fileContent = fileCache.get(absPath);
    if (fileContent === undefined) {
      if (!fs.existsSync(absPath) || !fs.statSync(absPath).isFile()) {
        fileContent = null;
      } else {
        try {
          fileContent = fs.readFileSync(absPath, "utf8");
        } catch {
          fileContent = null;
        }
      }
      fileCache.set(absPath, fileContent);
    }

    if (fileContent === null) {
      errors.push(`${label} anchor file "${relFile}" does not exist on disk under project root.`);
      continue;
    }

    const candidates = [targetName];
    const lastSegment = targetName.split(/(?:\.|::)/).pop();
    if (lastSegment && lastSegment !== targetName) {
      candidates.push(lastSegment);
    }
    const found = candidates.some((candidate) => fileContent.includes(candidate));
    if (!found) {
      errors.push(`${label} anchor symbol/test "${targetName}" was not found in "${relFile}".`);
    }
  }
}

function writeFailureJson(errors: string[]): number {
  const failure: BuildTraceAuditFailure = { ok: false, errors };
  process.stdout.write(`${JSON.stringify(failure, null, 2)}\n`);
  return 1;
}

function main(argv: string[]): number {
  let parsedArgs: ReturnType<typeof parseArgs>;
  try {
    parsedArgs = parseArgs({
      args: argv,
      allowPositionals: true,
      options: {
        "design-trace": { type: "string", multiple: true },
        "project-root": { type: "string" },
        markdown: { type: "boolean", default: false },
      },
    });
  } catch (error) {
    const detail = error instanceof Error ? error.message : String(error);
    return writeFailureJson([
      `${detail}. Usage: node validate_build_trace.mjs <path/to/trace.json> [--design-trace <path/to/locked-design-trace.json>] [--project-root <dir>] [--markdown]`,
    ]);
  }

  if (parsedArgs.positionals.length !== 1) {
    return writeFailureJson([
      "Usage: node validate_build_trace.mjs <path/to/trace.json> [--design-trace <path/to/locked-design-trace.json>] [--project-root <dir>] [--markdown]",
    ]);
  }

  const designTraceArgs = parsedArgs.values["design-trace"] as string[] | undefined;
  if (designTraceArgs !== undefined && designTraceArgs.length > 1) {
    return writeFailureJson(["Option --design-trace may only be specified once."]);
  }

  const tracePath = parsedArgs.positionals[0];
  let parsedTrace: unknown;
  try {
    parsedTrace = readJsonStrict(tracePath);
  } catch (error) {
    const detail = error instanceof Error ? error.message : String(error);
    return writeFailureJson([`Cannot read valid UTF-8 JSON at "${tracePath}": ${detail}`]);
  }

  let parsedDesignTrace: unknown;
  let designTracePath: string | undefined;
  if (designTraceArgs !== undefined && designTraceArgs.length === 1) {
    designTracePath = designTraceArgs[0];
    try {
      parsedDesignTrace = readJsonStrict(designTracePath);
    } catch (error) {
      const detail = error instanceof Error ? error.message : String(error);
      return writeFailureJson([
        `Cannot read valid UTF-8 JSON for --design-trace "${designTracePath}": ${detail}`,
      ]);
    }
  }

  const explicitRoot = parsedArgs.values["project-root"] as string | undefined;
  const projectRoot =
    explicitRoot ??
    deriveProjectRootFromTracePath(tracePath) ??
    (designTracePath ? deriveProjectRootFromTracePath(designTracePath) : undefined);

  const result = validateBuildTrace(parsedTrace, {
    designTrace: parsedDesignTrace,
    projectRoot,
    designTracePath,
  });
  if (result.ok === false) {
    return writeFailureJson(result.errors);
  }

  const shouldRenderMarkdown = parsedArgs.values.markdown === true;
  if (shouldRenderMarkdown === true) {
    const markdown = renderBuildTraceMarkdown(result);
    process.stdout.write(`${markdown}\n`);
  } else {
    process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  }
  return 0;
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
