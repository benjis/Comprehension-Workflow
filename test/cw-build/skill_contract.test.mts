import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

const REPO_ROOT = path.resolve(".");

function readText(relPath: string): string {
  return fs.readFileSync(path.join(REPO_ROOT, relPath), "utf8");
}

describe("cw-build skill contracts", () => {
  it("enforces Batch 1 inner-loop safety, anti-shortcut audit, regression scope, and downstream handoff", () => {
    const skill = readText("skills/cw-build/SKILL.md");

    // Principle 3: full / adjacent-slice regression suite requirement
    expect(skill).toContain("full project test suite");
    expect(skill).toMatch(/adjacent\/dependent slice test suites/i);
    expect(skill).toMatch(/never only the newly added test file/i);
    expect(skill).toMatch(/pre-existing test expectations\/adjacent contracts/i);

    // Principle 4: anti-shortcut audit in Verifier hard failure #2
    expect(skill).toContain("Test Cheating, Shortcuts, or Fabricated Trace Mapping");
    expect(skill).toMatch(/silently deleted\/skipped existing tests/i);
    expect(skill).toMatch(/shallow mock-only or happy-path-only tests/i);
    expect(skill).toMatch(/no-op stubs, or unimplemented `TODO` paths/i);
    expect(skill).toMatch(/leftover debug logs/i);

    // Principle 2: interface immutability & unapproved dependency hard failure #3
    expect(skill).toMatch(/unapproved public interface\/signature mutations/i);
    expect(skill).toMatch(/unapproved external runtime dependencies/i);

    // Principle 5: downstream handoff notes in Structural Delta
    expect(skill).toContain("Downstream Handoff");
  });

  it("enforces Batch 2 conditional contract/idempotence/error-hygiene tests and unified verifier config override", () => {
    const skill = readText("skills/cw-build/SKILL.md");

    // Principle 6: conditional contract, idempotence & error-hygiene tests
    expect(skill).toContain("Conditional Contract, Idempotence & Error-Hygiene Tests");
    expect(skill).toMatch(/producer–consumer boundaries/i);
    expect(skill).toMatch(/idempotence tests/i);
    expect(skill).toMatch(/never swallow exceptions silently/i);

    // Principle 7: .cw/config.yaml build.verifier.command precedence over $CW_VERIFIER_CMD
    expect(skill).toContain(".cw/config.yaml");
    expect(skill).toContain("build.verifier.command");
    expect(skill).toMatch(/fall back to `\$CW_VERIFIER_CMD`/i);
  });
});
