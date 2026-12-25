import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { validateDesignTrace } from "../../src/cw-design/validate_design_trace.mjs";

const VALIDATE_TRACE_SCRIPT = path.resolve("skills/cw-design/scripts/validate_design_trace.mjs");

const VALID_TRACE = {
  schemaVersion: 1,
  slice: "proration-refund",
  nodes: [
    { id: "R1", type: "requirement", kind: "business", summary: "Refund unused subscription days" },
    { id: "R2", type: "requirement", kind: "business", summary: "Use deterministic UTC billing" },
    { id: "D1", type: "design", kind: "rule", origin: "design", summary: "Compute UTC day delta" },
    {
      id: "EC1",
      type: "design",
      kind: "edge_case",
      origin: "design",
      summary: "Leap year February 29 boundary",
    },
    {
      id: "T1",
      type: "design",
      kind: "tradeoff",
      origin: "design",
      summary: "Store amounts in integer cents",
    },
  ],
  edges: [
    { from: "R1", to: "D1", relation: "realized_by" },
    { from: "R1", to: "EC1", relation: "bounded_by" },
    { from: "R2", to: "D1", relation: "realized_by" },
    { from: "R2", to: "T1", relation: "constrained_by" },
  ],
};

const tempDirs: string[] = [];

function writeTempTrace(content: string): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "cw-design-trace-"));
  tempDirs.push(dir);
  const tracePath = path.join(dir, "trace.json");
  fs.writeFileSync(tracePath, content, "utf8");
  return tracePath;
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("validateDesignTrace (unit)", () => {
  it("accepts a valid upper-half trace graph with empty warnings", () => {
    const result = validateDesignTrace(VALID_TRACE);
    expect(result).toEqual({
      ok: true,
      stats: {
        requirements: 2,
        designs: { rule: 1, edge_case: 1, tradeoff: 1 },
        edges: 4,
      },
      warnings: [],
    });
  });

  it("emits non-blocking warnings for orphan design nodes while keeping ok: true", () => {
    const withOrphanDesign = {
      ...VALID_TRACE,
      nodes: [
        ...VALID_TRACE.nodes,
        {
          id: "D2",
          type: "design",
          kind: "rule",
          origin: "design",
          summary: "Unlinked design rule",
        },
        {
          id: "T2",
          type: "design",
          kind: "tradeoff",
          origin: "design",
          summary: "Unlinked tradeoff",
        },
      ],
    };

    const result = validateDesignTrace(withOrphanDesign);
    expect(result.ok).toBe(true);
    if (result.ok) {
      expect(result.stats.designs).toEqual({ rule: 2, edge_case: 1, tradeoff: 2 });
      expect(result.warnings).toHaveLength(2);
      expect(result.warnings[0]).toContain("D2");
      expect(result.warnings[1]).toContain("T2");
    }
  });

  it("rejects invalid root, schemaVersion, slice, nodes, or edges types", () => {
    expect(validateDesignTrace(null).ok).toBe(false);
    expect(validateDesignTrace([]).ok).toBe(false);

    const badRoot = validateDesignTrace({
      schemaVersion: 2,
      slice: "  ",
      nodes: "not-an-array",
      edges: {},
    });
    expect(badRoot.ok).toBe(false);
    if (!badRoot.ok) {
      expect(badRoot.errors.some((e) => e.includes("schemaVersion"))).toBe(true);
      expect(badRoot.errors.some((e) => e.includes('"slice"'))).toBe(true);
      expect(badRoot.errors.some((e) => e.includes('"nodes"'))).toBe(true);
      expect(badRoot.errors.some((e) => e.includes('"edges"'))).toBe(true);
    }
  });

  it("rejects missing requirement nodes", () => {
    const result = validateDesignTrace({
      schemaVersion: 1,
      slice: "empty-reqs",
      nodes: [{ id: "D1", type: "design", kind: "rule", origin: "design", summary: "Rule only" }],
      edges: [],
    });
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(result.errors.some((e) => e.includes('at least one "requirement"'))).toBe(true);
    }
  });

  it("rejects disallowed node types (code/test), invalid kinds, and build-delta origin", () => {
    const result = validateDesignTrace({
      schemaVersion: 1,
      slice: "bad-nodes",
      nodes: [
        { id: "R1", type: "requirement", kind: "business", summary: "Valid req" },
        { id: "D1", type: "design", kind: "rule", origin: "design", summary: "Valid rule" },
        { id: "D2", type: "design", kind: "rule", origin: "build-delta", summary: "Wrong origin" },
        { id: "D3", type: "design", kind: "unknown", origin: "design", summary: "Wrong kind" },
        { id: "C1", type: "code", kind: "symbol", anchor: "src/a.ts#fn", summary: "Code node" },
        { id: "AT1", type: "test", kind: "acceptance", anchor: "test/a.ts#t", summary: "Test" },
      ],
      edges: [{ from: "R1", to: "D1", relation: "realized_by" }],
    });
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(result.errors.some((e) => e.includes('Node "D2"') && e.includes("origin"))).toBe(true);
      expect(result.errors.some((e) => e.includes('Node "D3"') && e.includes("kind"))).toBe(true);
      expect(result.errors.some((e) => e.includes('Node "C1"') && e.includes('"code"'))).toBe(true);
      expect(result.errors.some((e) => e.includes('Node "AT1"') && e.includes('"test"'))).toBe(
        true,
      );
    }
  });

  it("rejects duplicate node IDs and dangling edges", () => {
    const result = validateDesignTrace({
      schemaVersion: 1,
      slice: "dup-and-dangling",
      nodes: [
        { id: "R1", type: "requirement", kind: "business", summary: "Req 1" },
        { id: "D1", type: "design", kind: "rule", origin: "design", summary: "Rule 1" },
        { id: "D1", type: "design", kind: "rule", origin: "design", summary: "Duplicate ID" },
      ],
      edges: [
        { from: "R1", to: "D1", relation: "realized_by" },
        { from: "R1", to: "MISSING", relation: "realized_by" },
        { from: "GHOST", to: "D1", relation: "realized_by" },
      ],
    });
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(result.errors.some((e) => e.includes('Duplicate node id "D1"'))).toBe(true);
      expect(result.errors.some((e) => e.includes('dangling "to" reference "MISSING"'))).toBe(true);
      expect(result.errors.some((e) => e.includes('dangling "from" reference "GHOST"'))).toBe(true);
    }
  });

  it("rejects invalid relation names, topology mismatches, duplicate edges, and orphan requirements", () => {
    const result = validateDesignTrace({
      schemaVersion: 1,
      slice: "bad-edges",
      nodes: [
        { id: "R1", type: "requirement", kind: "business", summary: "Req 1" },
        { id: "R2", type: "requirement", kind: "business", summary: "Orphan req" },
        { id: "D1", type: "design", kind: "rule", origin: "design", summary: "Rule 1" },
        { id: "EC1", type: "design", kind: "edge_case", origin: "design", summary: "Edge 1" },
      ],
      edges: [
        { from: "R1", to: "D1", relation: "realized_by" },
        { from: "R1", to: "D1", relation: "realized_by" },
        { from: "R1", to: "EC1", relation: "realized_by" },
        { from: "D1", to: "EC1", relation: "bounded_by" },
        { from: "R1", to: "D1", relation: "implemented_by" },
      ],
    });
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(result.errors.some((e) => e.includes("Duplicate edge"))).toBe(true);
      expect(result.errors.some((e) => e.includes("violates topology"))).toBe(true);
      expect(result.errors.some((e) => e.includes('disallowed relation "implemented_by"'))).toBe(
        true,
      );
      expect(result.errors.some((e) => e.includes('Requirement "R2" has no outgoing edge'))).toBe(
        true,
      );
    }
  });
});

describe("validate_design_trace.mjs (CLI acceptance)", () => {
  it("exits 0 and outputs structured JSON summary with warnings array for valid trace.json", () => {
    const tracePath = writeTempTrace(JSON.stringify(VALID_TRACE, null, 2));
    const proc = spawnSync(process.execPath, [VALIDATE_TRACE_SCRIPT, tracePath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    const out = JSON.parse(proc.stdout);
    expect(out).toEqual({
      ok: true,
      stats: {
        requirements: 2,
        designs: { rule: 1, edge_case: 1, tradeoff: 1 },
        edges: 4,
      },
      warnings: [],
    });
  });

  it("exits 0 with populated warnings when an unlinked design node exists", () => {
    const tracePath = writeTempTrace(
      JSON.stringify(
        {
          ...VALID_TRACE,
          nodes: [
            ...VALID_TRACE.nodes,
            {
              id: "EC9",
              type: "design",
              kind: "edge_case",
              origin: "design",
              summary: "Standalone edge case",
            },
          ],
        },
        null,
        2,
      ),
    );
    const proc = spawnSync(process.execPath, [VALIDATE_TRACE_SCRIPT, tracePath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    const out = JSON.parse(proc.stdout);
    expect(out.ok).toBe(true);
    expect(out.warnings).toHaveLength(1);
    expect(out.warnings[0]).toContain("EC9");
  });

  it("exits 1 with JSON errors on invalid trace, malformed JSON, or missing CLI argument", () => {
    const badTracePath = writeTempTrace(
      JSON.stringify({
        schemaVersion: 1,
        slice: "broken",
        nodes: [{ id: "R1", type: "requirement", kind: "business", summary: "Orphan" }],
        edges: [],
      }),
    );
    const badProc = spawnSync(process.execPath, [VALIDATE_TRACE_SCRIPT, badTracePath], {
      encoding: "utf8",
    });
    expect(badProc.status).toBe(1);
    const badOut = JSON.parse(badProc.stdout);
    expect(badOut.ok).toBe(false);
    expect(badOut.errors.some((e: string) => e.includes('Requirement "R1"'))).toBe(true);

    const malformedPath = writeTempTrace("{ not valid json");
    const malformedProc = spawnSync(process.execPath, [VALIDATE_TRACE_SCRIPT, malformedPath], {
      encoding: "utf8",
    });
    expect(malformedProc.status).toBe(1);
    expect(JSON.parse(malformedProc.stdout).ok).toBe(false);

    const noArgProc = spawnSync(process.execPath, [VALIDATE_TRACE_SCRIPT], { encoding: "utf8" });
    expect(noArgProc.status).toBe(1);
    expect(JSON.parse(noArgProc.stdout).ok).toBe(false);
  });
});
