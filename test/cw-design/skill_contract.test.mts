import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

const REPO_ROOT = path.resolve(".");

function readText(relPath: string): string {
  return fs.readFileSync(path.join(REPO_ROOT, relPath), "utf8");
}

describe("cw-design & dumb-it-down skill contracts", () => {
  it("bundles standalone dumb-it-down skill with valid frontmatter and 5-part mental model", () => {
    const content = readText("skills/dumb-it-down/SKILL.md");
    expect(content).toMatch(/^---\r?\nname:\s*dumb-it-down\r?\n/m);
    expect(content).toContain("One-Sentence Mental Anchor");
    expect(content).toContain("Easy to Change vs. Hard to Undo");
  });

  it("defines single-shot adversarial reviewer prompt with anti-over-engineering guardrails", () => {
    const prompt = readText("skills/cw-design/assets/adversarial-reviewer.md");
    expect(prompt).toMatch(/single-shot|single pass/i);
    expect(prompt).toMatch(/at most 5|maximum 5/i);
    expect(prompt).toContain("🔴 Blocker");
    expect(prompt).toContain("🟡 Tradeoff");
    expect(prompt).toMatch(/no style/i);
    expect(prompt).toMatch(/speculative abstraction/i);
    expect(prompt).toContain("slice.md");
    expect(prompt).toContain("design.md");
  });

  it("wires automatic Adversarial Design Review, .cw/config.yaml fallback, and 3-action approval menu in cw-design", () => {
    const skill = readText("skills/cw-design/SKILL.md");

    // Automatic single-shot adversarial review & triage table
    expect(skill).toContain("Adversarial Design Review");
    expect(skill).toContain("assets/adversarial-reviewer.md");
    expect(skill).toContain("Adversarial Review Triage Table");
    expect(skill).toContain("🔴 Blocker");
    expect(skill).toContain("🟡 Tradeoff");

    // Optional .cw/config.yaml with stdin/stdout external runner & host sub-agent default
    expect(skill).toContain(".cw/config.yaml");
    expect(skill).toContain("scripts/resolve_config.mjs");
    expect(skill).toContain("design.adversarial_review.command");
    expect(skill).toContain("stdin");
    expect(skill).toContain("stdout");

    // 3-action approval menu mirroring cw-build, with Explain strictly read-only via dumb-it-down
    expect(skill).toContain("**`Approve`**");
    expect(skill).toContain("**`Explain`**");
    expect(skill).toContain("**`Revise`**");
    expect(skill).toContain("dumb-it-down");
    expect(skill).toMatch(/strictly read-only/i);
  });

  it("defines Headless Mode Protocol in cw-design SKILL.md and backtick-wrapped Blast Radius paths in design-draft.md", () => {
    const skill = readText("skills/cw-design/SKILL.md");
    const template = readText("skills/cw-design/assets/design-draft.md");

    // Blast Radius path format requirement in SKILL.md & template
    expect(skill).toMatch(/backtick-wrapped repo-relative POSIX path/i);
    expect(template).toMatch(/-\s+`\{\{[^}]+\}\}`/);

    // Headless Mode Protocol anchors
    expect(skill).toContain("Headless Mode Protocol");
    expect(skill).toContain("HEADLESS");
    expect(skill).toContain("HEADLESS OVERRIDE");
    expect(skill).toMatch(/at most \*\*1\*\*|at most 1|maximum 1/i);
    expect(skill).toContain("🔴 Blocker");
    expect(skill).toContain("🟡 Tradeoff");
    expect(skill).toMatch(/never.*approve_design\.mjs|do not.*approve_design\.mjs/i);
    expect(skill).toMatch(/never.*trace\.json|do not.*trace\.json/i);
  });

  it("enforces Upstream Slice Handoff and Interface Immutability & Dependency Hygiene in cw-design SKILL.md", () => {
    const skill = readText("skills/cw-design/SKILL.md");

    // Principle 5: cross-slice handoff reading from Blocked by parents
    expect(skill).toContain("Upstream Slice Handoff");
    expect(skill).toContain("Blocked by");
    expect(skill).toContain("build-design.md");

    // Principle 2: interface immutability & explicit dependency declaration
    expect(skill).toContain("Interface Immutability & Dependency Hygiene");
    expect(skill).toMatch(/public module interfaces\/signatures as immutable/i);
    expect(skill).toMatch(/external runtime dependency.*Irreversible Trade-offs/i);
  });

  it("enforces Batch 2 conditional contract/idempotence/error hygiene and majority-solution critique", () => {
    const skill = readText("skills/cw-design/SKILL.md");
    const reviewer = readText("skills/cw-design/assets/adversarial-reviewer.md");

    // Principle 6: conditional boundary contract, idempotence & error hygiene
    expect(skill).toMatch(/producer–consumer payload\/field\/format\/status contracts/i);
    expect(skill).toMatch(/idempotence behavior/i);
    expect(skill).toMatch(/non-swallowing, non-leaking error handling/i);

    // Principle 7: majority-solution vs project-fit critique
    expect(reviewer).toMatch(/majority solution/i);
    expect(reviewer).toMatch(/simpler local fit/i);
  });

  it("enforces Batch 3 Tracer Bullet tagging in cw-slices and conditional Visual / CLI Theme Contract in cw-design", () => {
    const slicesSkill = readText("skills/cw-slices/SKILL.md");
    const designSkill = readText("skills/cw-design/SKILL.md");
    const designTemplate = readText("skills/cw-design/assets/design-draft.md");

    // Principle 1: Tracer Bullet Phase 1 backbone vs Phase 2 enhancement tagging
    expect(slicesSkill).toContain("Tracer Bullet Path");
    expect(slicesSkill).toContain("Phase 1: Core Backbone");
    expect(slicesSkill).toContain("**Tracer Bullet:** Yes | No");

    // Principle 8: conditional Visual / CLI Theme Contract (omit for backend-only slices)
    expect(designSkill).toContain("### Visual / CLI Theme Contract");
    expect(designSkill).toMatch(/omit for backend-only slices/i);
    expect(designSkill).toContain("NO_COLOR");
    expect(designTemplate).toContain("### Visual / CLI Theme Contract");
    expect(designTemplate).toMatch(/omit for backend-only slices/i);
  });
});
