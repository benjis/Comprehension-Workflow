#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

export type DesignKind = "rule" | "edge_case" | "tradeoff";
export type DesignRelation = "realized_by" | "bounded_by" | "constrained_by";

export interface DesignTraceStats {
  requirements: number;
  designs: {
    rule: number;
    edge_case: number;
    tradeoff: number;
  };
  edges: number;
}

export type DesignTraceValidationResult =
  | { ok: true; stats: DesignTraceStats; warnings: string[] }
  | { ok: false; errors: string[] };

interface ValidNode {
  id: string;
  type: "requirement" | "design";
  kind: "business" | DesignKind;
}

const DESIGN_KINDS = new Set<string>(["rule", "edge_case", "tradeoff"]);

const RELATION_TARGET_KIND: Record<DesignRelation, DesignKind> = {
  realized_by: "rule",
  bounded_by: "edge_case",
  constrained_by: "tradeoff",
};

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function isNonEmptyString(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}

export function validateDesignTrace(input: unknown): DesignTraceValidationResult {
  const errors: string[] = [];

  if (!isPlainObject(input)) {
    return { ok: false, errors: ["Trace root must be a JSON object."] };
  }

  if (input.schemaVersion !== 1) {
    errors.push(
      `Unsupported or missing schemaVersion (expected 1, got ${JSON.stringify(input.schemaVersion)}).`,
    );
  }

  if (!isNonEmptyString(input.slice)) {
    errors.push('Field "slice" must be a non-empty string.');
  }

  if (!Array.isArray(input.nodes)) {
    errors.push('Field "nodes" must be an array.');
  }

  if (!Array.isArray(input.edges)) {
    errors.push('Field "edges" must be an array.');
  }

  if (!Array.isArray(input.nodes) || !Array.isArray(input.edges)) {
    return { ok: false, errors };
  }

  const nodeMap = new Map<string, ValidNode>();
  const designs: DesignTraceStats["designs"] = { rule: 0, edge_case: 0, tradeoff: 0 };
  let requirements = 0;

  for (let i = 0; i < input.nodes.length; i += 1) {
    const raw = input.nodes[i];
    if (!isPlainObject(raw)) {
      errors.push(`nodes[${i}] must be a JSON object.`);
      continue;
    }

    const id = isNonEmptyString(raw.id) ? raw.id.trim() : null;
    const label = id ? `Node "${id}"` : `nodes[${i}]`;

    if (!id) {
      errors.push(`nodes[${i}] is missing a non-empty string "id".`);
    } else if (nodeMap.has(id)) {
      errors.push(`Duplicate node id "${id}".`);
    }

    if (!isNonEmptyString(raw.summary)) {
      errors.push(`${label} is missing a non-empty string "summary".`);
    }

    const type = raw.type;
    if (type !== "requirement" && type !== "design") {
      errors.push(
        `${label} has disallowed type ${JSON.stringify(type)} in design-phase trace (only "requirement" and "design" are allowed).`,
      );
      continue;
    }

    if (type === "requirement") {
      if (raw.kind !== "business") {
        errors.push(
          `${label} has invalid kind ${JSON.stringify(raw.kind)} for type "requirement" (expected "business").`,
        );
        continue;
      }
      if (id && !nodeMap.has(id)) {
        nodeMap.set(id, { id, type: "requirement", kind: "business" });
        requirements += 1;
      }
      continue;
    }

    // type === "design"
    let designValid = true;
    if (typeof raw.kind !== "string" || !DESIGN_KINDS.has(raw.kind)) {
      errors.push(
        `${label} has invalid kind ${JSON.stringify(raw.kind)} for type "design" (expected "rule", "edge_case", or "tradeoff").`,
      );
      designValid = false;
    }
    if (raw.origin !== "design") {
      errors.push(
        `${label} has invalid origin ${JSON.stringify(raw.origin)} in design-phase trace (expected "design").`,
      );
      designValid = false;
    }
    if (designValid && id && !nodeMap.has(id)) {
      const kind = raw.kind as DesignKind;
      nodeMap.set(id, { id, type: "design", kind });
      designs[kind] += 1;
    }
  }

  if (requirements === 0) {
    errors.push('Trace graph must contain at least one "requirement" node.');
  }

  const seenEdges = new Set<string>();
  const reqOutgoing = new Set<string>();
  const designIncoming = new Set<string>();

  for (let i = 0; i < input.edges.length; i += 1) {
    const raw = input.edges[i];
    if (!isPlainObject(raw)) {
      errors.push(`edges[${i}] must be a JSON object.`);
      continue;
    }

    const from = isNonEmptyString(raw.from) ? raw.from.trim() : null;
    const to = isNonEmptyString(raw.to) ? raw.to.trim() : null;
    const relation = isNonEmptyString(raw.relation) ? raw.relation.trim() : null;

    if (!from || !to || !relation) {
      errors.push(`edges[${i}] must have non-empty string fields "from", "to", and "relation".`);
      continue;
    }

    const fromNode = nodeMap.get(from);
    const toNode = nodeMap.get(to);

    if (!fromNode) {
      errors.push(`edges[${i}] has dangling "from" reference "${from}".`);
    }
    if (!toNode) {
      errors.push(`edges[${i}] has dangling "to" reference "${to}".`);
    }

    if (!(relation in RELATION_TARGET_KIND)) {
      errors.push(
        `edges[${i}] has disallowed relation "${relation}" in design-phase trace (expected "realized_by", "bounded_by", or "constrained_by").`,
      );
      continue;
    }

    if (!fromNode || !toNode) continue;

    const expectedTargetKind = RELATION_TARGET_KIND[relation as DesignRelation];
    if (
      fromNode.type !== "requirement" ||
      toNode.type !== "design" ||
      toNode.kind !== expectedTargetKind
    ) {
      errors.push(
        `edges[${i}] (${from} --${relation}--> ${to}) violates topology: "${relation}" requires requirement -> design (${expectedTargetKind}), got ${fromNode.type} (${fromNode.kind}) -> ${toNode.type} (${toNode.kind}).`,
      );
      continue;
    }

    const edgeKey = `${from}\0${to}\0${relation}`;
    if (seenEdges.has(edgeKey)) {
      errors.push(`Duplicate edge (${from} --${relation}--> ${to}).`);
      continue;
    }
    seenEdges.add(edgeKey);
    reqOutgoing.add(from);
    designIncoming.add(to);
  }

  const warnings: string[] = [];
  for (const node of nodeMap.values()) {
    if (node.type === "requirement" && !reqOutgoing.has(node.id)) {
      errors.push(`Requirement "${node.id}" has no outgoing edge to any design node.`);
    } else if (node.type === "design" && !designIncoming.has(node.id)) {
      warnings.push(
        `Design node "${node.id}" (${node.kind}) has no incoming edge from any requirement.`,
      );
    }
  }

  if (errors.length > 0) {
    return { ok: false, errors };
  }

  return {
    ok: true,
    stats: {
      requirements,
      designs,
      edges: input.edges.length,
    },
    warnings,
  };
}

function readJsonStrict(filePath: string): unknown {
  const bytes = fs.readFileSync(filePath);
  const text = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  return JSON.parse(text);
}

function main(argv: string[]): number {
  const tracePath = argv[0];
  if (!tracePath || argv.length !== 1 || tracePath.startsWith("-")) {
    const out: DesignTraceValidationResult = {
      ok: false,
      errors: ["Usage: node validate_design_trace.mjs <path/to/trace.json>"],
    };
    process.stdout.write(`${JSON.stringify(out, null, 2)}\n`);
    return 1;
  }

  let parsed: unknown;
  try {
    parsed = readJsonStrict(tracePath);
  } catch (error) {
    const detail = error instanceof Error ? error.message : String(error);
    const out: DesignTraceValidationResult = {
      ok: false,
      errors: [`Cannot read valid UTF-8 JSON from "${tracePath}": ${detail}`],
    };
    process.stdout.write(`${JSON.stringify(out, null, 2)}\n`);
    return 1;
  }

  const result = validateDesignTrace(parsed);
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  return result.ok ? 0 : 1;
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
