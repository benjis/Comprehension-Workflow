import { describe, expect, it } from "vitest";
import { buildTraceGuide } from "../../src/cw-walkthrough/trace_overview.mts";

function createSampleTrace() {
  return {
    schemaVersion: 1,
    slice: "proration-refund",
    nodes: [
      {
        id: "R1",
        type: "requirement",
        kind: "business",
        summary: "按天折算退款",
      },
      {
        id: "R2",
        type: "requirement",
        kind: "business",
        summary: "支持跨月边界退款",
      },
      {
        id: "D1",
        type: "design",
        kind: "rule",
        origin: "design",
        summary: "按 UTC 自然日计算剩余天数",
      },
      {
        id: "EC1",
        type: "design",
        kind: "edge_case",
        origin: "design",
        summary: "月末最后一天取消不产生负天数",
      },
      {
        id: "D2",
        type: "design",
        kind: "rule",
        origin: "build-delta",
        summary: "抽取日期解析辅助函数",
      },
      {
        id: "C1",
        type: "code",
        kind: "symbol",
        anchor: "src/proration.ts#calcRefund",
      },
      {
        id: "C2",
        type: "code",
        kind: "symbol",
        anchor: "src/proration.ts#parseCalendarDate",
      },
      {
        id: "AT1",
        type: "test",
        kind: "acceptance",
        anchor: "test/proration.test.ts#refunds unused days",
      },
      {
        id: "UT1",
        type: "test",
        kind: "unit",
        anchor: "test/proration.test.ts#handles month end",
      },
      {
        id: "UT2",
        type: "test",
        kind: "unit",
        anchor: "test/proration.test.ts#parses utc dates",
      },
    ],
    edges: [
      { from: "R1", to: "D1", relation: "realized_by" },
      { from: "R1", to: "EC1", relation: "bounded_by" },
      { from: "R2", to: "EC1", relation: "bounded_by" },
      { from: "R1", to: "D2", relation: "realized_by" },
      { from: "D1", to: "C1", relation: "implemented_by" },
      { from: "EC1", to: "C1", relation: "implemented_by" },
      { from: "D2", to: "C2", relation: "implemented_by" },
      { from: "R1", to: "AT1", relation: "verified_by" },
      { from: "EC1", to: "UT1", relation: "verified_by" },
      { from: "C1", to: "UT1", relation: "exercised_by" },
      { from: "C2", to: "UT2", relation: "exercised_by" },
    ],
  };
}

describe("buildTraceGuide (unit)", () => {
  it("sorts reading_order by hotspot impact and aggregates deduplicated human-readable symbol_context", () => {
    const outcome = buildTraceGuide(createSampleTrace());
    expect(outcome.ok).toBe(true);
    if (!outcome.ok) {
      return;
    }

    const { guide } = outcome;
    expect(guide.reading_order).toEqual([
      {
        anchor: "src/proration.ts#calcRefund",
        is_hotspot: true,
        design_count: 2,
        requirement_count: 2,
      },
      {
        anchor: "src/proration.ts#parseCalendarDate",
        is_hotspot: false,
        design_count: 1,
        requirement_count: 1,
      },
    ]);

    expect(guide.symbol_context["src/proration.ts#calcRefund"]).toEqual({
      requirements: ["按天折算退款", "支持跨月边界退款"],
      designs: [
        { kind: "rule", origin: "design", summary: "按 UTC 自然日计算剩余天数" },
        { kind: "edge_case", origin: "design", summary: "月末最后一天取消不产生负天数" },
      ],
      tests: [
        { anchor: "test/proration.test.ts#refunds unused days", kind: "acceptance" },
        { anchor: "test/proration.test.ts#handles month end", kind: "unit" },
      ],
      is_hotspot: true,
    });

    expect(guide.symbol_context["src/proration.ts#parseCalendarDate"]).toEqual({
      requirements: ["按天折算退款"],
      designs: [{ kind: "rule", origin: "build-delta", summary: "抽取日期解析辅助函数" }],
      tests: [
        { anchor: "test/proration.test.ts#refunds unused days", kind: "acceptance" },
        { anchor: "test/proration.test.ts#parses utc dates", kind: "unit" },
      ],
      is_hotspot: false,
    });
  });

  it("treats a symbol linked to >=2 transitive requirements through 1 design as a hotspot and breaks ties deterministically", () => {
    const trace = {
      schemaVersion: 1,
      slice: "tie-break",
      nodes: [
        { id: "R1", type: "requirement", kind: "business", summary: "需求 A" },
        { id: "R2", type: "requirement", kind: "business", summary: "需求 B" },
        { id: "D1", type: "design", kind: "rule", origin: "design", summary: "共享核心规则" },
        { id: "D2", type: "design", kind: "rule", origin: "design", summary: "独立规则" },
        { id: "C1", type: "code", kind: "symbol", anchor: "src/z.ts#normalFn" },
        { id: "C2", type: "code", kind: "symbol", anchor: "src/a.ts#sharedFn" },
        { id: "C3", type: "code", kind: "symbol", anchor: "src/b.ts#normalFn" },
      ],
      edges: [
        { from: "R1", to: "D1", relation: "realized_by" },
        { from: "R2", to: "D1", relation: "realized_by" },
        { from: "R1", to: "D2", relation: "realized_by" },
        { from: "D1", to: "C2", relation: "implemented_by" },
        { from: "D2", to: "C1", relation: "implemented_by" },
        { from: "D2", to: "C3", relation: "implemented_by" },
      ],
    };

    const outcome = buildTraceGuide(trace);
    expect(outcome.ok).toBe(true);
    if (!outcome.ok) {
      return;
    }

    expect(outcome.guide.reading_order).toEqual([
      { anchor: "src/a.ts#sharedFn", is_hotspot: true, design_count: 1, requirement_count: 2 },
      { anchor: "src/b.ts#normalFn", is_hotspot: false, design_count: 1, requirement_count: 1 },
      { anchor: "src/z.ts#normalFn", is_hotspot: false, design_count: 1, requirement_count: 1 },
    ]);
  });

  it("keeps unowned code nodes at the end of reading_order with their direct exercised_by tests", () => {
    const trace = createSampleTrace();
    trace.nodes.push(
      {
        id: "C9",
        type: "code",
        kind: "symbol",
        anchor: "src/proration.ts#formatDebug",
      },
      {
        id: "UT9",
        type: "test",
        kind: "unit",
        anchor: "test/proration.test.ts#formats debug line",
      },
    );
    trace.edges.push({ from: "C9", to: "UT9", relation: "exercised_by" });

    const outcome = buildTraceGuide(trace);
    expect(outcome.ok).toBe(true);
    if (!outcome.ok) {
      return;
    }

    const lastEntry = outcome.guide.reading_order[outcome.guide.reading_order.length - 1];
    expect(lastEntry).toEqual({
      anchor: "src/proration.ts#formatDebug",
      is_hotspot: false,
      design_count: 0,
      requirement_count: 0,
    });
    expect(outcome.guide.symbol_context["src/proration.ts#formatDebug"]).toEqual({
      requirements: [],
      designs: [],
      tests: [{ anchor: "test/proration.test.ts#formats debug line", kind: "unit" }],
      is_hotspot: false,
    });
  });

  it("handles docs/template/test slices with zero code nodes cleanly", () => {
    const docsTrace = {
      schemaVersion: 1,
      slice: "prompt-only-slice",
      nodes: [
        { id: "R1", type: "requirement", kind: "business", summary: "更新提示词约束" },
        { id: "D1", type: "design", kind: "rule", origin: "design", summary: "增加只读约定" },
        {
          id: "AT1",
          type: "test",
          kind: "acceptance",
          anchor: "test/skill.test.ts#checks SKILL.md",
        },
      ],
      edges: [
        { from: "R1", to: "D1", relation: "realized_by" },
        { from: "R1", to: "AT1", relation: "verified_by" },
      ],
    };

    const outcome = buildTraceGuide(docsTrace);
    expect(outcome.ok).toBe(true);
    if (!outcome.ok) {
      return;
    }

    expect(outcome.guide.reading_order).toEqual([]);
    expect(outcome.guide.symbol_context).toEqual({});
  });

  it("falls back to node id when summary is blank and skips dangling edges or empty-anchor code nodes", () => {
    const trickyTrace = {
      schemaVersion: 1,
      slice: "defensive-check",
      nodes: [
        { id: "R1", type: "requirement", kind: "business", summary: "" },
        { id: "D1", type: "design", kind: "rule", origin: "design", summary: "   " },
        { id: "C1", type: "code", kind: "symbol", anchor: "src/core.ts#run" },
        { id: "C_EMPTY", type: "code", kind: "symbol", anchor: "   " },
      ],
      edges: [
        { from: "R1", to: "D1", relation: "realized_by" },
        { from: "D1", to: "C1", relation: "implemented_by" },
        { from: "D1", to: "C1", relation: "implemented_by" },
        { from: "R1", to: "MISSING", relation: "bounded_by" },
      ],
    };

    const outcome = buildTraceGuide(trickyTrace);
    expect(outcome.ok).toBe(true);
    if (!outcome.ok) {
      return;
    }

    expect(outcome.guide.reading_order).toHaveLength(1);
    expect(outcome.guide.symbol_context["src/core.ts#run"]).toEqual({
      requirements: ["R1"],
      designs: [{ kind: "rule", origin: "design", summary: "D1" }],
      tests: [],
      is_hotspot: false,
    });
  });

  it("returns degraded warning outcome when schemaVersion is unsupported or payload is malformed", () => {
    const wrongVersion = buildTraceGuide({ schemaVersion: 2, slice: "x", nodes: [], edges: [] });
    expect(wrongVersion.ok).toBe(false);
    if (!wrongVersion.ok) {
      expect(wrongVersion.warning).toMatch(/schemaVersion/i);
    }

    const notObject = buildTraceGuide("not-json-object");
    expect(notObject.ok).toBe(false);
    if (!notObject.ok) {
      expect(notObject.warning).toContain("Skipped Trace Guide");
    }
  });
});
