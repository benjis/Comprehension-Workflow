import { spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import {
  renderBuildTraceMarkdown,
  validateBuildTrace,
} from "../../src/cw-build/validate_build_trace.mjs";

const CLI_PATH = path.resolve("skills/cw-build/scripts/validate_build_trace.mjs");
const tempDirs: string[] = [];

function createTempDir(): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "cw-build-trace-test-"));
  tempDirs.push(dir);
  return dir;
}

function makeDesignBaseline() {
  return {
    schemaVersion: 1,
    slice: "proration-refund",
    nodes: [
      {
        id: "R1",
        type: "requirement",
        kind: "business",
        summary: "Refund unused subscription days",
      },
      {
        id: "R2",
        type: "requirement",
        kind: "business",
        summary: "Handle leap year dates accurately",
      },
      {
        id: "D1",
        type: "design",
        kind: "rule",
        origin: "design",
        summary: "Compute pro-rata by UTC calendar days",
      },
      {
        id: "EC1",
        type: "design",
        kind: "edge_case",
        origin: "design",
        summary: "Feb 29 renewal boundary",
      },
      {
        id: "T1",
        type: "design",
        kind: "tradeoff",
        origin: "design",
        summary: "Use integer cents instead of decimal library",
      },
    ],
    edges: [
      { from: "R1", to: "D1", relation: "realized_by" },
      { from: "R1", to: "T1", relation: "constrained_by" },
      { from: "R2", to: "EC1", relation: "bounded_by" },
    ],
  };
}

function makeValidFullTrace() {
  return {
    schemaVersion: 1,
    slice: "proration-refund",
    nodes: [
      {
        id: "R1",
        type: "requirement",
        kind: "business",
        summary: "Refund unused subscription days",
      },
      {
        id: "R2",
        type: "requirement",
        kind: "business",
        summary: "Handle leap year dates accurately",
      },
      {
        id: "D1",
        type: "design",
        kind: "rule",
        origin: "design",
        summary: "Compute pro-rata by UTC calendar days",
      },
      {
        id: "EC1",
        type: "design",
        kind: "edge_case",
        origin: "design",
        summary: "Feb 29 renewal boundary",
      },
      {
        id: "T1",
        type: "design",
        kind: "tradeoff",
        origin: "design",
        summary: "Use integer cents instead of decimal library",
      },
      { id: "C1", type: "code", kind: "symbol", anchor: "src/proration.ts#calculateRefund" },
      {
        id: "AT1",
        type: "test",
        kind: "acceptance",
        anchor: "test/proration.test.ts#refunds unused days",
      },
      {
        id: "AT2",
        type: "test",
        kind: "acceptance",
        anchor: "test/proration.test.ts#handles feb 29 renewal",
      },
      {
        id: "UT1",
        type: "test",
        kind: "unit",
        anchor: "test/proration.unit.test.ts#rounds cents down",
      },
    ],
    edges: [
      { from: "R1", to: "D1", relation: "realized_by" },
      { from: "R1", to: "T1", relation: "constrained_by" },
      { from: "R2", to: "EC1", relation: "bounded_by" },
      { from: "D1", to: "C1", relation: "implemented_by" },
      { from: "R1", to: "AT1", relation: "verified_by" },
      { from: "EC1", to: "AT2", relation: "verified_by" },
      { from: "D1", to: "UT1", relation: "verified_by" },
      { from: "C1", to: "UT1", relation: "exercised_by" },
    ],
  };
}

afterEach(() => {
  while (tempDirs.length > 0) {
    const dir = tempDirs.pop();
    if (dir !== undefined) {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  }
});

describe("validateBuildTrace (unit)", () => {
  it("accepts a valid full trace graph including indirect R* -> EC* -> AT* acceptance coverage and untested T*", () => {
    const result = validateBuildTrace(makeValidFullTrace(), {
      designTrace: makeDesignBaseline(),
    });
    expect(result.ok).toBe(true);
    if (result.ok) {
      expect(result.stats).toEqual({
        requirements: 2,
        designs: { rule: 1, edge_case: 1, tradeoff: 1, build_delta: 0 },
        code: 1,
        tests: { acceptance: 2, unit: 1, pbt: 0 },
        edges: 8,
      });
      expect(result.audit.acceptanceGaps).toEqual([]);
      expect(result.audit.edgeCaseGaps).toEqual([]);
      expect(result.audit.unownedCode).toEqual([]);
      expect(result.audit.highFanInHotspots).toEqual([]);
      expect(result.audit.buildDeltas).toEqual([]);
    }
  });

  it("blocks when a requirement has no direct or indirect acceptance test", () => {
    const trace = makeValidFullTrace();
    trace.edges = trace.edges.filter((edge) => !(edge.from === "R1" && edge.to === "AT1"));
    const result = validateBuildTrace(trace);
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(result.errors.some((msg) => msg.includes('"R1"') && /acceptance/i.test(msg))).toBe(
        true,
      );
    }
  });

  it("blocks when an edge_case has no direct verified_by test even if its implemented code has a unit test", () => {
    const trace = makeValidFullTrace();
    trace.edges = trace.edges.filter((edge) => !(edge.from === "EC1" && edge.to === "AT2"));
    trace.edges.push({ from: "R2", to: "AT2", relation: "verified_by" });
    trace.edges.push({ from: "EC1", to: "C1", relation: "implemented_by" });

    const result = validateBuildTrace(trace);
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(
        result.errors.some((msg) => msg.includes('"EC1"') && /edge_case|edge case/i.test(msg)),
      ).toBe(true);
    }
  });

  it("blocks when requirements are deleted, modified, or added compared to --design-trace, or slice mismatches", () => {
    const baseline = makeDesignBaseline();

    const modified = makeValidFullTrace();
    modified.nodes[0] = {
      id: "R1",
      type: "requirement",
      kind: "business",
      summary: "Tampered summary",
    };
    const modResult = validateBuildTrace(modified, { designTrace: baseline });
    expect(modResult.ok).toBe(false);
    if (!modResult.ok) {
      expect(modResult.errors.some((msg) => msg.includes('"R1"'))).toBe(true);
    }

    const added = makeValidFullTrace();
    added.nodes.push({
      id: "R3",
      type: "requirement",
      kind: "business",
      summary: "Injected requirement",
    });
    added.edges.push({ from: "R3", to: "AT1", relation: "verified_by" });
    const addResult = validateBuildTrace(added, { designTrace: baseline });
    expect(addResult.ok).toBe(false);
    if (!addResult.ok) {
      expect(addResult.errors.some((msg) => msg.includes('"R3"'))).toBe(true);
    }

    const wrongSlice = makeValidFullTrace();
    wrongSlice.slice = "other-slice";
    const sliceResult = validateBuildTrace(wrongSlice, { designTrace: baseline });
    expect(sliceResult.ok).toBe(false);
    if (!sliceResult.ok) {
      expect(sliceResult.errors.some((msg) => /slice/i.test(msg))).toBe(true);
    }
  });

  it("reports Unowned Code warnings, High Fan-In Hotspots, and Build Delta Summary together while returning ok: true", () => {
    const trace = makeValidFullTrace();
    trace.nodes.push(
      {
        id: "D2",
        type: "design",
        kind: "rule",
        origin: "build-delta",
        summary: "Extract shared calendar helper",
      },
      { id: "C2", type: "code", kind: "symbol", anchor: "src/proration.ts#formatDebug" },
    );
    trace.edges.push(
      { from: "R2", to: "D2", relation: "realized_by" },
      { from: "EC1", to: "C1", relation: "implemented_by" },
      { from: "D2", to: "C1", relation: "implemented_by" },
    );

    const result = validateBuildTrace(trace, { designTrace: makeDesignBaseline() });
    expect(result.ok).toBe(true);
    if (result.ok) {
      expect(result.stats.designs.build_delta).toBe(1);
      expect(result.audit.unownedCode).toEqual([
        { id: "C2", anchor: "src/proration.ts#formatDebug" },
      ]);
      expect(result.audit.highFanInHotspots).toEqual([
        {
          id: "C1",
          anchor: "src/proration.ts#calculateRefund",
          designIds: ["D1", "D2", "EC1"],
          requirementIds: ["R1", "R2"],
        },
      ]);
      expect(result.audit.buildDeltas).toEqual([
        { id: "D2", kind: "rule", summary: "Extract shared calendar helper" },
      ]);

      const markdown = renderBuildTraceMarkdown(result);
      expect(markdown).toContain("| 检查项 | 状态 | 说明 |");
      expect(markdown).toContain("测试覆盖缺口");
      expect(markdown).toContain("未关联设计的代码");
      expect(markdown).toContain("实现期设计调整");
      expect(markdown).toContain("#### 重点审阅代码");
      expect(markdown).toContain("| 符号与位置 | 影响范围 |");
      expect(markdown).not.toContain("关联的设计与需求");
      expect(markdown).toContain("C1");
      expect(markdown).toContain("#### 未关联设计的代码");
      expect(markdown).toContain("C2");
      expect(markdown).toContain("#### 实现期设计调整");
      expect(markdown).toContain("D2");
    }
  });

  it("caps highFanInHotspots to Top 3 sorted by fan-in descending when more than 3 symbols qualify", () => {
    const trace = makeValidFullTrace();
    trace.nodes.push(
      { id: "D2", type: "design", kind: "rule", origin: "design", summary: "Rule 2" },
      { id: "D3", type: "design", kind: "rule", origin: "design", summary: "Rule 3" },
      { id: "D4", type: "design", kind: "rule", origin: "design", summary: "Rule 4" },
      { id: "C2", type: "code", kind: "symbol", anchor: "src/app.ts#fnTwo" },
      { id: "C3", type: "code", kind: "symbol", anchor: "src/app.ts#fnThree" },
      { id: "C4", type: "code", kind: "symbol", anchor: "src/app.ts#fnFour" },
      { id: "C5", type: "code", kind: "symbol", anchor: "src/app.ts#fnFive" },
    );
    trace.edges.push(
      { from: "R1", to: "D2", relation: "realized_by" },
      { from: "R2", to: "D3", relation: "realized_by" },
      { from: "R2", to: "D4", relation: "realized_by" },
      // C1: 2 designs (D1, D2)
      { from: "D2", to: "C1", relation: "implemented_by" },
      // C2: 4 designs (D1, D2, D3, D4) -> #1
      { from: "D1", to: "C2", relation: "implemented_by" },
      { from: "D2", to: "C2", relation: "implemented_by" },
      { from: "D3", to: "C2", relation: "implemented_by" },
      { from: "D4", to: "C2", relation: "implemented_by" },
      // C3: 3 designs (D1, D2, D3) -> #2
      { from: "D1", to: "C3", relation: "implemented_by" },
      { from: "D2", to: "C3", relation: "implemented_by" },
      { from: "D3", to: "C3", relation: "implemented_by" },
      // C4: 2 designs (D1, D3) with 2 reqs -> #3 (beats C1 which has 1 req)
      { from: "D1", to: "C4", relation: "implemented_by" },
      { from: "D3", to: "C4", relation: "implemented_by" },
      // C5: 2 designs (D3, D4) with 1 req
      { from: "D3", to: "C5", relation: "implemented_by" },
      { from: "D4", to: "C5", relation: "implemented_by" },
    );

    const result = validateBuildTrace(trace);
    expect(result.ok).toBe(true);
    if (result.ok) {
      expect(result.audit.highFanInHotspots.map((h) => h.id)).toEqual(["C2", "C3", "C4"]);
      const markdown = renderBuildTraceMarkdown(result);
      expect(markdown).toContain("#### 重点审阅代码");
      expect(markdown).toContain("`C2`");
      expect(markdown).toContain("`C3`");
      expect(markdown).toContain("`C4`");
      expect(markdown).not.toContain("`C5`");
    }
  });

  it("omits highFanInHotspots section when all symbols have identical fan-in with no standout hotspot", () => {
    const trace = makeValidFullTrace();
    trace.nodes.push(
      { id: "D2", type: "design", kind: "rule", origin: "design", summary: "Rule 2" },
      { id: "C2", type: "code", kind: "symbol", anchor: "src/app.ts#fnTwo" },
      { id: "C3", type: "code", kind: "symbol", anchor: "src/app.ts#fnThree" },
    );
    trace.edges.push(
      { from: "R1", to: "D2", relation: "realized_by" },
      // All 3 owned symbols have identical fan-in: 2 designs / 1 req
      { from: "D2", to: "C1", relation: "implemented_by" },
      { from: "D1", to: "C2", relation: "implemented_by" },
      { from: "D2", to: "C2", relation: "implemented_by" },
      { from: "D1", to: "C3", relation: "implemented_by" },
      { from: "D2", to: "C3", relation: "implemented_by" },
    );

    const result = validateBuildTrace(trace);
    expect(result.ok).toBe(true);
    if (result.ok) {
      expect(result.audit.highFanInHotspots).toEqual([]);
      const markdown = renderBuildTraceMarkdown(result);
      expect(markdown).not.toContain("#### 重点审阅代码");
    }
  });

  it("passes cleanly for a docs/prompt slice with zero code nodes", () => {
    const trace = {
      schemaVersion: 1,
      slice: "prompt-only-slice",
      nodes: [
        { id: "R1", type: "requirement", kind: "business", summary: "Enforce handoff rule" },
        {
          id: "D1",
          type: "design",
          kind: "rule",
          origin: "design",
          summary: "Stop after approval",
        },
        {
          id: "AT1",
          type: "test",
          kind: "acceptance",
          anchor: "test/skill.test.ts#enforces handoff",
        },
      ],
      edges: [
        { from: "R1", to: "D1", relation: "realized_by" },
        { from: "R1", to: "AT1", relation: "verified_by" },
      ],
    };

    const result = validateBuildTrace(trace);
    expect(result.ok).toBe(true);
    if (result.ok) {
      expect(result.stats.code).toBe(0);
      expect(result.audit.unownedCode).toEqual([]);
      expect(result.audit.highFanInHotspots).toEqual([]);
    }
  });

  it("rejects schema violations, invalid anchors, dangling edges, topology mismatches, and duplicate edges", () => {
    const invalid = {
      schemaVersion: 2,
      slice: "",
      nodes: [
        { id: "R1", type: "requirement", kind: "business", summary: "Req" },
        { id: "R1", type: "requirement", kind: "business", summary: "Dup" },
        { id: "D1", type: "design", kind: "tradeoff", origin: "unknown", summary: "Tradeoff" },
        { id: "T2", type: "design", kind: "tradeoff", origin: "design", summary: "Valid tradeoff" },
        { id: "C1", type: "code", kind: "symbol", anchor: "missing-hash" },
        { id: "C2", type: "code", kind: "symbol", anchor: "src/app.ts#run" },
        { id: "AT1", type: "test", kind: "acceptance", anchor: "#missing-file" },
        { id: "AT2", type: "test", kind: "acceptance", anchor: "test/app.test.ts#runs" },
      ],
      edges: [
        { from: "T2", to: "C2", relation: "implemented_by" },
        { from: "R1", to: "MISSING", relation: "realized_by" },
        { from: "R1", to: "AT2", relation: "verified_by" },
        { from: "R1", to: "AT2", relation: "verified_by" },
      ],
    };

    const result = validateBuildTrace(invalid);
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(result.errors.some((msg) => /schemaVersion/i.test(msg))).toBe(true);
      expect(result.errors.some((msg) => /Duplicate node id/i.test(msg))).toBe(true);
      expect(result.errors.some((msg) => /origin/i.test(msg))).toBe(true);
      expect(result.errors.some((msg) => /anchor/i.test(msg))).toBe(true);
      expect(result.errors.some((msg) => /dangling/i.test(msg))).toBe(true);
      expect(result.errors.some((msg) => /violates topology/i.test(msg))).toBe(true);
      expect(result.errors.some((msg) => /Duplicate edge/i.test(msg))).toBe(true);
    }
  });

  it("diagnoses reversed edge direction across all 6 relations with copy-pasteable Fix JSON", () => {
    const trace = makeValidFullTrace();
    trace.edges = [
      { from: "D1", to: "R1", relation: "realized_by" },
      { from: "EC1", to: "R2", relation: "bounded_by" },
      { from: "T1", to: "R1", relation: "constrained_by" },
      { from: "C1", to: "D1", relation: "implemented_by" },
      { from: "AT1", to: "R1", relation: "verified_by" },
      { from: "UT1", to: "C1", relation: "exercised_by" },
    ];

    const result = validateBuildTrace(trace);
    expect(result.ok).toBe(false);
    if (!result.ok) {
      const expectedFixes = [
        'reverse edge direction to { "from": "R1", "to": "D1", "relation": "realized_by" }',
        'reverse edge direction to { "from": "R2", "to": "EC1", "relation": "bounded_by" }',
        'reverse edge direction to { "from": "R1", "to": "T1", "relation": "constrained_by" }',
        'reverse edge direction to { "from": "D1", "to": "C1", "relation": "implemented_by" }',
        'reverse edge direction to { "from": "R1", "to": "AT1", "relation": "verified_by" }',
        'reverse edge direction to { "from": "C1", "to": "UT1", "relation": "exercised_by" }',
      ];
      for (const expectedFix of expectedFixes) {
        expect(
          result.errors.some(
            (msg) => msg.includes("violates topology") && msg.includes(expectedFix),
          ),
        ).toBe(true);
      }
    }
  });

  it("diagnoses wrong relation in same direction and recommends the exact valid relation", () => {
    const trace = makeValidFullTrace();
    trace.edges.push(
      { from: "R1", to: "EC1", relation: "realized_by" },
      { from: "R1", to: "T1", relation: "realized_by" },
      { from: "C1", to: "UT1", relation: "verified_by" },
      { from: "D1", to: "UT1", relation: "exercised_by" },
    );

    const result = validateBuildTrace(trace);
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(
        result.errors.some((msg) =>
          msg.includes(
            'Fix: change relation to "bounded_by" ({ "from": "R1", "to": "EC1", "relation": "bounded_by" })',
          ),
        ),
      ).toBe(true);
      expect(
        result.errors.some((msg) =>
          msg.includes(
            'Fix: change relation to "constrained_by" ({ "from": "R1", "to": "T1", "relation": "constrained_by" })',
          ),
        ),
      ).toBe(true);
      expect(
        result.errors.some((msg) =>
          msg.includes(
            'Fix: change relation to "exercised_by" ({ "from": "C1", "to": "UT1", "relation": "exercised_by" })',
          ),
        ),
      ).toBe(true);
      expect(
        result.errors.some((msg) =>
          msg.includes(
            'Fix: change relation to "verified_by" ({ "from": "D1", "to": "UT1", "relation": "verified_by" })',
          ),
        ),
      ).toBe(true);
    }
  });

  it("diagnoses combined reversed direction + wrong relation in one step", () => {
    const trace = makeValidFullTrace();
    trace.edges.push(
      { from: "EC1", to: "R1", relation: "realized_by" },
      { from: "UT1", to: "C1", relation: "verified_by" },
    );

    const result = validateBuildTrace(trace);
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(
        result.errors.some((msg) =>
          msg.includes(
            'Fix: reverse edge direction and change relation to "bounded_by" ({ "from": "R1", "to": "EC1", "relation": "bounded_by" })',
          ),
        ),
      ).toBe(true);
      expect(
        result.errors.some((msg) =>
          msg.includes(
            'Fix: reverse edge direction and change relation to "exercised_by" ({ "from": "C1", "to": "UT1", "relation": "exercised_by" })',
          ),
        ),
      ).toBe(true);
    }
  });

  it("gives targeted endpoint mismatch hints for requirement->unit, rule->acceptance, tradeoff->code, and generic mismatches", () => {
    const trace = makeValidFullTrace();
    trace.edges.push(
      { from: "R1", to: "UT1", relation: "verified_by" },
      { from: "D1", to: "AT1", relation: "verified_by" },
      { from: "T1", to: "C1", relation: "implemented_by" },
      { from: "AT1", to: "UT1", relation: "realized_by" },
    );

    const result = validateBuildTrace(trace);
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(
        result.errors.some(
          (msg) =>
            msg.includes("R1 --verified_by--> UT1") &&
            msg.includes('Allowed for "verified_by":') &&
            msg.includes("acceptance") &&
            msg.includes("Fix:"),
        ),
      ).toBe(true);
      expect(
        result.errors.some(
          (msg) =>
            msg.includes("D1 --verified_by--> AT1") &&
            msg.includes("unit") &&
            msg.includes("pbt") &&
            msg.includes("Fix:"),
        ),
      ).toBe(true);
      expect(
        result.errors.some(
          (msg) =>
            msg.includes("T1 --implemented_by--> C1") &&
            msg.includes("tradeoff") &&
            msg.includes("constrained_by") &&
            msg.includes("Fix:"),
        ),
      ).toBe(true);
      expect(
        result.errors.some(
          (msg) =>
            msg.includes("AT1 --realized_by--> UT1") &&
            msg.includes('Allowed for "realized_by":') &&
            msg.includes("Fix:"),
        ),
      ).toBe(true);
    }
  });

  it("recommends a valid relation or lists all 6 relations for unknown relation names", () => {
    const trace = makeValidFullTrace();
    trace.edges.push(
      { from: "R1", to: "EC1", relation: "covers" },
      { from: "AT1", to: "UT1", relation: "depends_on" },
    );

    const result = validateBuildTrace(trace);
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(
        result.errors.some(
          (msg) =>
            msg.includes('unknown relation "covers"') &&
            msg.includes("Fix:") &&
            msg.includes('"bounded_by"'),
        ),
      ).toBe(true);
      expect(
        result.errors.some(
          (msg) =>
            msg.includes('unknown relation "depends_on"') &&
            msg.includes("Fix:") &&
            msg.includes("realized_by") &&
            msg.includes("exercised_by"),
        ),
      ).toBe(true);
    }
  });

  it("includes actionable edge templates and candidate test lists (with >5 truncation and empty-test hint) for coverage gaps", () => {
    // 1. With available tests
    const withCandidates = makeValidFullTrace();
    withCandidates.edges = withCandidates.edges.filter(
      (edge) =>
        !(edge.from === "R1" && edge.to === "AT1") && !(edge.from === "EC1" && edge.to === "AT2"),
    );
    const resCandidates = validateBuildTrace(withCandidates);
    expect(resCandidates.ok).toBe(false);
    if (!resCandidates.ok) {
      expect(
        resCandidates.errors.some(
          (msg) =>
            msg.includes('Acceptance coverage gap: Requirement "R1"') &&
            msg.includes('Fix: add { "from": "R1", "to": "<AT_ID>", "relation": "verified_by" }') &&
            msg.includes("Available acceptance tests: AT1, AT2."),
        ),
      ).toBe(true);
      expect(
        resCandidates.errors.some(
          (msg) =>
            msg.includes('Edge case coverage gap: Design edge_case "EC1"') &&
            msg.includes(
              'Fix: add a direct edge { "from": "EC1", "to": "<TEST_ID>", "relation": "verified_by" }',
            ) &&
            msg.includes("Available tests: AT1, AT2, UT1."),
        ),
      ).toBe(true);
    }

    // 2. With zero test nodes
    const noTests = {
      schemaVersion: 1,
      slice: "no-tests-slice",
      nodes: [
        { id: "R1", type: "requirement", kind: "business", summary: "Req 1" },
        { id: "EC1", type: "design", kind: "edge_case", origin: "design", summary: "Edge 1" },
      ],
      edges: [{ from: "R1", to: "EC1", relation: "bounded_by" }],
    };
    const resNoTests = validateBuildTrace(noTests);
    expect(resNoTests.ok).toBe(false);
    if (!resNoTests.ok) {
      expect(
        resNoTests.errors.some(
          (msg) =>
            msg.includes('Acceptance coverage gap: Requirement "R1"') &&
            msg.includes("No acceptance test nodes exist yet"),
        ),
      ).toBe(true);
      expect(
        resNoTests.errors.some(
          (msg) =>
            msg.includes('Edge case coverage gap: Design edge_case "EC1"') &&
            msg.includes("No test nodes exist yet"),
        ),
      ).toBe(true);
    }

    // 3. With > 5 candidate tests (truncation)
    const manyTests = makeValidFullTrace();
    manyTests.nodes.push(
      { id: "AT3", type: "test", kind: "acceptance", anchor: "test/a.test.ts#t3" },
      { id: "AT4", type: "test", kind: "acceptance", anchor: "test/a.test.ts#t4" },
      { id: "AT5", type: "test", kind: "acceptance", anchor: "test/a.test.ts#t5" },
      { id: "AT6", type: "test", kind: "acceptance", anchor: "test/a.test.ts#t6" },
      { id: "AT7", type: "test", kind: "acceptance", anchor: "test/a.test.ts#t7" },
    );
    manyTests.edges = manyTests.edges.filter(
      (edge) =>
        !(edge.from === "R1" && edge.to === "AT1") && !(edge.from === "EC1" && edge.to === "AT2"),
    );
    const resMany = validateBuildTrace(manyTests);
    expect(resMany.ok).toBe(false);
    if (!resMany.ok) {
      expect(
        resMany.errors.some(
          (msg) =>
            msg.includes('Acceptance coverage gap: Requirement "R1"') &&
            msg.includes("Available acceptance tests: AT1, AT2, AT3, AT4, AT5 ... (+2 more)."),
        ),
      ).toBe(true);
      expect(
        resMany.errors.some(
          (msg) =>
            msg.includes('Edge case coverage gap: Design edge_case "EC1"') &&
            msg.includes("Available tests: AT1, AT2, UT1, AT3, AT4 ... (+3 more)."),
        ),
      ).toBe(true);
    }
  });

  it("includes actionable Fix hints for invalid anchors, dangling edges from skipped nodes, and --design-trace tampering", () => {
    const baseline = makeDesignBaseline();

    // Invalid anchor + skipped node causing dangling edge
    const badAnchorAndSkipped = {
      schemaVersion: 1,
      slice: "proration-refund",
      nodes: [
        {
          id: "R1",
          type: "requirement",
          kind: "business",
          summary: "Refund unused subscription days",
        },
        { id: "C1", type: "code", kind: "symbol", anchor: "no-hash-here" },
        { id: "AT1", type: "test", kind: "acceptance", anchor: "test/a.test.ts#" },
      ],
      edges: [
        { from: "R1", to: "AT1", relation: "verified_by" },
        { from: "C1", to: "AT1", relation: "exercised_by" },
      ],
    };
    const resAnchor = validateBuildTrace(badAnchorAndSkipped);
    expect(resAnchor.ok).toBe(false);
    if (!resAnchor.ok) {
      expect(
        resAnchor.errors.some(
          (msg) =>
            msg.includes('Node "C1"') &&
            msg.includes('"no-hash-here"') &&
            msg.includes("Fix:") &&
            msg.includes("#"),
        ),
      ).toBe(true);
      expect(
        resAnchor.errors.some(
          (msg) =>
            msg.includes('Node "AT1"') &&
            msg.includes('"test/a.test.ts#"') &&
            msg.includes("Fix:") &&
            msg.includes("#"),
        ),
      ).toBe(true);
      expect(
        resAnchor.errors.some(
          (msg) =>
            msg.includes('dangling "from" reference "C1"') &&
            msg.includes("Fix:") &&
            msg.includes("skipped"),
        ),
      ).toBe(true);
    }

    // Deleted requirement
    const deletedReq = makeValidFullTrace();
    deletedReq.nodes = deletedReq.nodes.filter((n) => n.id !== "R2");
    deletedReq.edges = deletedReq.edges.filter((e) => e.from !== "R2" && e.to !== "R2");
    const resDeleted = validateBuildTrace(deletedReq, { designTrace: baseline });
    expect(resDeleted.ok).toBe(false);
    if (!resDeleted.ok) {
      expect(
        resDeleted.errors.some(
          (msg) =>
            msg.includes('Requirement "R2"') &&
            msg.includes("deleted") &&
            msg.includes("Fix:") &&
            msg.includes("restore"),
        ),
      ).toBe(true);
    }

    // Modified requirement
    const modifiedReq = makeValidFullTrace();
    modifiedReq.nodes[0] = {
      id: "R1",
      type: "requirement",
      kind: "business",
      summary: "Changed text",
    };
    const resModified = validateBuildTrace(modifiedReq, { designTrace: baseline });
    expect(resModified.ok).toBe(false);
    if (!resModified.ok) {
      expect(
        resModified.errors.some(
          (msg) =>
            msg.includes('Requirement "R1"') &&
            msg.includes("modified") &&
            msg.includes("Fix:") &&
            msg.includes("Refund unused subscription days"),
        ),
      ).toBe(true);
    }

    // Added requirement
    const addedReq = makeValidFullTrace();
    addedReq.nodes.push({
      id: "R3",
      type: "requirement",
      kind: "business",
      summary: "New requirement",
    });
    addedReq.edges.push({ from: "R3", to: "AT1", relation: "verified_by" });
    const resAdded = validateBuildTrace(addedReq, { designTrace: baseline });
    expect(resAdded.ok).toBe(false);
    if (!resAdded.ok) {
      expect(
        resAdded.errors.some(
          (msg) =>
            msg.includes('Requirement "R3"') &&
            msg.includes("added") &&
            msg.includes("Fix:") &&
            msg.includes("build-delta"),
        ),
      ).toBe(true);
    }
  });
});

describe("validate_build_trace.mjs (CLI acceptance)", () => {
  it("exits 0 with JSON output on valid trace + --design-trace, and exits 0 with Markdown on --markdown", () => {
    const dir = createTempDir();
    const designPath = path.join(dir, "trace.json");
    const buildPath = path.join(dir, "trace.build.tmp.json");
    fs.writeFileSync(designPath, JSON.stringify(makeDesignBaseline(), null, 2), "utf8");
    fs.writeFileSync(buildPath, JSON.stringify(makeValidFullTrace(), null, 2), "utf8");

    const jsonProc = spawnSync(
      process.execPath,
      [CLI_PATH, buildPath, "--design-trace", designPath],
      { encoding: "utf8" },
    );
    expect(jsonProc.status).toBe(0);
    const parsed = JSON.parse(jsonProc.stdout);
    expect(parsed.ok).toBe(true);
    expect(parsed.audit.acceptanceGaps).toEqual([]);

    const mdProc = spawnSync(
      process.execPath,
      [CLI_PATH, buildPath, "--design-trace", designPath, "--markdown"],
      { encoding: "utf8" },
    );
    expect(mdProc.status).toBe(0);
    expect(mdProc.stdout).toContain("| 检查项 | 状态 | 说明 |");
    expect(mdProc.stdout).toContain("测试覆盖缺口");
    expect(mdProc.stdout).toContain("未关联设计的代码");
    expect(mdProc.stdout).toContain("实现期设计调整");
  });

  it("exits 1 with structured JSON errors on hard gate failure or missing CLI argument", () => {
    const dir = createTempDir();
    const badPath = path.join(dir, "bad.json");
    const trace = makeValidFullTrace();
    trace.edges = trace.edges.filter((edge) => !(edge.from === "R1" && edge.to === "AT1"));
    fs.writeFileSync(badPath, JSON.stringify(trace, null, 2), "utf8");

    const failProc = spawnSync(process.execPath, [CLI_PATH, badPath, "--markdown"], {
      encoding: "utf8",
    });
    expect(failProc.status).toBe(1);
    const parsed = JSON.parse(failProc.stdout);
    expect(parsed.ok).toBe(false);
    expect(parsed.errors.length).toBeGreaterThan(0);

    const noArgProc = spawnSync(process.execPath, [CLI_PATH], { encoding: "utf8" });
    expect(noArgProc.status).toBe(1);
    expect(JSON.parse(noArgProc.stdout).ok).toBe(false);
  });

  it("outputs actionable Fix guidance in CLI JSON errors for reversed edges, wrong relations, and coverage gaps", () => {
    const dir = createTempDir();
    const badPath = path.join(dir, "bad-topology.json");
    const trace = makeValidFullTrace();
    trace.edges = trace.edges.filter((edge) => !(edge.from === "R1" && edge.to === "AT1"));
    trace.edges.push(
      { from: "AT1", to: "R1", relation: "verified_by" },
      { from: "C1", to: "UT1", relation: "verified_by" },
    );
    fs.writeFileSync(badPath, JSON.stringify(trace, null, 2), "utf8");

    const proc = spawnSync(process.execPath, [CLI_PATH, badPath], { encoding: "utf8" });
    expect(proc.status).toBe(1);
    const parsed = JSON.parse(proc.stdout);
    expect(parsed.ok).toBe(false);
    expect(
      parsed.errors.some(
        (msg: string) =>
          msg.includes("AT1 --verified_by--> R1") &&
          msg.includes(
            'Fix: reverse edge direction to { "from": "R1", "to": "AT1", "relation": "verified_by" }',
          ),
      ),
    ).toBe(true);
    expect(
      parsed.errors.some(
        (msg: string) =>
          msg.includes("C1 --verified_by--> UT1") &&
          msg.includes(
            'Fix: change relation to "exercised_by" ({ "from": "C1", "to": "UT1", "relation": "exercised_by" })',
          ),
      ),
    ).toBe(true);
    expect(
      parsed.errors.some(
        (msg: string) =>
          msg.includes('Acceptance coverage gap: Requirement "R1"') &&
          msg.includes("Available acceptance tests: AT1, AT2."),
      ),
    ).toBe(true);
  });

  it("verifies code/test anchors exist on disk and enforces design.trace_sha256 lock when projectRoot is provided", () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "cw-trace-p0-"));
    tempDirs.push(dir);
    fs.mkdirSync(path.join(dir, "src"), { recursive: true });
    fs.mkdirSync(path.join(dir, "test"), { recursive: true });
    fs.mkdirSync(path.join(dir, ".cw", "slices", "proration-refund"), { recursive: true });

    fs.writeFileSync(
      path.join(dir, "src", "proration.ts"),
      "export function calculateRefund() { return 0; }\n",
      "utf8",
    );
    fs.writeFileSync(
      path.join(dir, "test", "proration.test.ts"),
      ['it("refunds unused days", () => {});', 'it("handles feb 29 renewal", () => {});', ""].join(
        "\n",
      ),
      "utf8",
    );
    fs.writeFileSync(
      path.join(dir, "test", "proration.unit.test.ts"),
      'it("rounds cents down", () => {});\n',
      "utf8",
    );

    const trace = makeValidFullTrace();
    const designBaseline = makeDesignBaseline();
    const designTracePath = path.join(dir, ".cw", "slices", "proration-refund", "trace.json");
    const designTraceJson = `${JSON.stringify(designBaseline, null, 2)}\n`;
    fs.writeFileSync(designTracePath, designTraceJson, "utf8");

    const buildTracePath = path.join(
      dir,
      ".cw",
      "slices",
      "proration-refund",
      "trace.build.tmp.json",
    );
    fs.writeFileSync(buildTracePath, `${JSON.stringify(trace, null, 2)}\n`, "utf8");

    // Seed state.json with matching trace_sha256
    const goodHash = crypto
      .createHash("sha256")
      .update(fs.readFileSync(designTracePath))
      .digest("hex");
    const statePath = path.join(dir, ".cw", "state.json");
    fs.writeFileSync(
      statePath,
      JSON.stringify(
        {
          schema_version: 1,
          active_slice: "proration-refund",
          slices: {
            "proration-refund": {
              slice_id: "proration-refund",
              status: "implementing",
              design: {
                path: ".cw/slices/proration-refund/design.md",
                sha256: "abc",
                trace_sha256: goodHash,
                revision: 1,
              },
            },
          },
        },
        null,
        2,
      ),
      "utf8",
    );

    const okProc = spawnSync(
      process.execPath,
      [CLI_PATH, buildTracePath, "--design-trace", designTracePath],
      { encoding: "utf8" },
    );
    expect(okProc.status).toBe(0);

    // Fabricated symbol fails
    const fakeTrace = makeValidFullTrace();
    fakeTrace.nodes[5].anchor = "src/proration.ts#nonExistentFunction";
    fs.writeFileSync(buildTracePath, `${JSON.stringify(fakeTrace, null, 2)}\n`, "utf8");
    const fakeProc = spawnSync(
      process.execPath,
      [CLI_PATH, buildTracePath, "--design-trace", designTracePath],
      { encoding: "utf8" },
    );
    expect(fakeProc.status).toBe(1);
    expect(fakeProc.stdout).toContain("nonExistentFunction");

    // Tampered locked trace.json fails even if build trace anchors are valid
    fs.writeFileSync(buildTracePath, `${JSON.stringify(trace, null, 2)}\n`, "utf8");
    fs.writeFileSync(designTracePath, `${designTraceJson}\n`, "utf8");
    const tamperProc = spawnSync(
      process.execPath,
      [CLI_PATH, buildTracePath, "--design-trace", designTracePath],
      { encoding: "utf8" },
    );
    expect(tamperProc.status).toBe(1);
    expect(tamperProc.stdout).toContain("Design trace tampering detected");
  });
});
