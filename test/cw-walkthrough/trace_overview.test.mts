import { describe, expect, it } from "vitest";
import { buildTraceOverview } from "../../src/cw-walkthrough/trace_overview.mts";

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
        id: "T1",
        type: "design",
        kind: "tradeoff",
        origin: "design",
        summary: "固定按 UTC 结算，不做本地时区折算",
      },
      {
        id: "C1",
        type: "code",
        kind: "symbol",
        anchor: "src/proration.ts#calcRefund",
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
    ],
    edges: [
      { from: "R1", to: "D1", relation: "realized_by" },
      { from: "R1", to: "T1", relation: "constrained_by" },
      { from: "R2", to: "EC1", relation: "bounded_by" },
      { from: "R1", to: "EC1", relation: "bounded_by" },
      { from: "D1", to: "C1", relation: "implemented_by" },
      { from: "EC1", to: "C1", relation: "implemented_by" },
      { from: "R1", to: "AT1", relation: "verified_by" },
      { from: "EC1", to: "UT1", relation: "verified_by" },
      { from: "C1", to: "UT1", relation: "exercised_by" },
    ],
  };
}

describe("buildTraceOverview (unit)", () => {
  it("renders GitHub-native Mermaid, R* -> Design -> Code / Test index, High Fan-In Hotspots, and sorted deduplicated symbol_tags", () => {
    const outcome = buildTraceOverview(createSampleTrace());
    expect(outcome.ok).toBe(true);
    if (!outcome.ok) {
      return;
    }

    const { overview } = outcome;
    expect(overview.mermaid.startsWith("flowchart LR\n")).toBe(true);
    expect(overview.mermaid).toContain('R1["R1: 按天折算退款"]');
    expect(overview.mermaid).toContain(
      '-->|realized_by| D1["D1 (rule): 按 UTC 自然日计算剩余天数"]',
    );
    expect(overview.mermaid).toContain(
      '-->|implemented_by| C1["C1: src/proration.ts#calcRefund [Hotspot]"]',
    );
    expect(overview.mermaid).toContain(
      '-.->|verified_by| AT1["AT1 (acceptance): test/proration.test.ts#refunds unused days"]',
    );
    expect(overview.mermaid).toContain(
      'EC1 -.->|verified_by| UT1["UT1 (unit): test/proration.test.ts#handles month end"]',
    );
    expect(overview.mermaid).toContain("C1 -.->|exercised_by| UT1");

    expect(overview.index_markdown).toContain("| Requirement | Design | Code | Test |");
    expect(overview.index_markdown).toContain("`R1` 按天折算退款");
    expect(overview.index_markdown).toContain("`C1` (`src/proration.ts#calcRefund`) 🔥");
    expect(overview.index_markdown).toContain("`AT1`, `UT1`");
    expect(overview.index_markdown).not.toContain("Unlinked / Unowned");

    expect(overview.hotspots).toEqual([
      {
        id: "C1",
        anchor: "src/proration.ts#calcRefund",
        design_ids: ["D1", "EC1"],
        requirement_ids: ["R1", "R2"],
      },
    ]);

    expect(overview.symbol_tags).toEqual({
      "src/proration.ts#calcRefund": {
        tags: ["R1", "R2", "D1", "EC1"],
        is_hotspot: true,
      },
    });
  });

  it("includes Unlinked / Unowned row only when unowned code or unlinked build-delta design nodes exist", () => {
    const trace = createSampleTrace();
    trace.nodes.push(
      {
        id: "D9",
        type: "design",
        kind: "rule",
        origin: "build-delta",
        summary: "提取日期解析辅助函数",
      },
      {
        id: "C9",
        type: "code",
        kind: "symbol",
        anchor: "src/proration.ts#formatDebug",
      },
    );

    const outcome = buildTraceOverview(trace);
    expect(outcome.ok).toBe(true);
    if (!outcome.ok) {
      return;
    }

    expect(outcome.overview.mermaid).toContain(
      'D9["D9 (rule, build-delta): 提取日期解析辅助函数"]',
    );
    expect(outcome.overview.mermaid).toContain('C9["C9: src/proration.ts#formatDebug"]');
    expect(outcome.overview.index_markdown).toContain("Unlinked / Unowned");
    expect(outcome.overview.index_markdown).toContain("`D9` (build-delta)");
    expect(outcome.overview.index_markdown).toContain("`C9` (`src/proration.ts#formatDebug`)");
  });

  it("handles docs/prompt slices with zero code nodes cleanly", () => {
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

    const outcome = buildTraceOverview(docsTrace);
    expect(outcome.ok).toBe(true);
    if (!outcome.ok) {
      return;
    }

    expect(outcome.overview.hotspots).toEqual([]);
    expect(outcome.overview.symbol_tags).toEqual({});
    expect(outcome.overview.index_markdown).toContain("| `R1` 更新提示词约束 | `D1` | — | `AT1` |");
  });

  it("escapes quotes/newlines, truncates long summaries, sanitizes reserved Mermaid IDs, and skips dangling or duplicate edges", () => {
    const longSummary =
      'Handle "quoted" #hash (parens)\nwith a very long description that definitely exceeds sixty characters in length';
    const trickyTrace = {
      schemaVersion: 1,
      slice: "tricky-mermaid",
      nodes: [
        { id: "end", type: "requirement", kind: "business", summary: longSummary },
        { id: "class-1", type: "design", kind: "rule", origin: "design", summary: "Safe rule" },
      ],
      edges: [
        { from: "end", to: "class-1", relation: "realized_by" },
        { from: "end", to: "class-1", relation: "realized_by" },
        { from: "end", to: "MISSING", relation: "bounded_by" },
      ],
    };

    const outcome = buildTraceOverview(trickyTrace);
    expect(outcome.ok).toBe(true);
    if (!outcome.ok) {
      return;
    }

    const { mermaid } = outcome.overview;
    expect(mermaid).toContain("n_end[");
    expect(mermaid).toContain("n_class_1[");
    expect(mermaid).not.toMatch(/^\s*end\[/m);
    expect(mermaid).not.toContain("MISSING");
    expect(mermaid).toContain("…");
    expect(mermaid).not.toContain('""');
    const edgeOccurrences = mermaid.match(/-->\|realized_by\|/g) ?? [];
    expect(edgeOccurrences.length).toBe(1);
  });

  it("returns degraded warning outcome when schemaVersion is unsupported or payload is malformed", () => {
    const wrongVersion = buildTraceOverview({ schemaVersion: 2, slice: "x", nodes: [], edges: [] });
    expect(wrongVersion.ok).toBe(false);
    if (!wrongVersion.ok) {
      expect(wrongVersion.warning).toMatch(/schemaVersion/i);
    }

    const notObject = buildTraceOverview("not-json-object");
    expect(notObject.ok).toBe(false);
    if (!notObject.ok) {
      expect(notObject.warning).toContain("Skipped Traceability Overview");
    }
  });
});
