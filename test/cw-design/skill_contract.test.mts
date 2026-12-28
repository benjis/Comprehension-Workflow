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
});
