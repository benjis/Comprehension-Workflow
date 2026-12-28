import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { parseCwConfigYaml, resolveCwConfig } from "../../src/cw-design/resolve_config.mts";

const RESOLVE_SCRIPT = path.resolve("skills/cw-design/scripts/resolve_config.mjs");
const tempDirs: string[] = [];

function makeTempProject(): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "cw-config-test-"));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("cw-design .cw/config.yaml resolution", () => {
  it("falls back to empty commands when .cw/config.yaml is absent", () => {
    const project = makeTempProject();
    const resolved = resolveCwConfig(project);

    expect(resolved).toEqual({
      config_path: null,
      found: false,
      design: {
        adversarial_review: {
          command: "",
        },
      },
      build: {
        verifier: {
          command: "",
        },
      },
    });
  });

  it("falls back to empty commands when .cw/config.yaml has empty or commented values", () => {
    const parsed = parseCwConfigYaml(`
# Project-level CW runner config
design:
  adversarial_review:
    command: ""   # Empty -> host read-only sub-agent
build:
  verifier:
    command: ''   # Reserved
`);

    expect(parsed.design.adversarial_review.command).toBe("");
    expect(parsed.build.verifier.command).toBe("");
  });

  it("parses configured design.adversarial_review.command and reserved build.verifier.command", () => {
    const project = makeTempProject();
    const cwDir = path.join(project, ".cw");
    fs.mkdirSync(cwDir, { recursive: true });
    fs.writeFileSync(
      path.join(cwDir, "config.yaml"),
      [
        "design:",
        "  adversarial_review:",
        '    command: "codex exec --sandbox read-only -"',
        "build:",
        "  verifier:",
        "    command: claude -p --permission-mode plan # inline comment",
      ].join("\n"),
      "utf8",
    );

    const resolved = resolveCwConfig(project);
    expect(resolved.found).toBe(true);
    expect(resolved.config_path).toBe(path.join(cwDir, "config.yaml"));
    expect(resolved.design.adversarial_review.command).toBe("codex exec --sandbox read-only -");
    expect(resolved.build.verifier.command).toBe("claude -p --permission-mode plan");
  });

  it("preserves # characters inside quoted command strings", () => {
    const parsed = parseCwConfigYaml(`
design:
  adversarial_review:
    command: "my-cli --tag 'v1#review'"
`);

    expect(parsed.design.adversarial_review.command).toBe("my-cli --tag 'v1#review'");
  });

  it("exposes a JSON CLI entrypoint and exits 1 on missing or invalid project paths", () => {
    const project = makeTempProject();
    const okRun = spawnSync(process.execPath, [RESOLVE_SCRIPT, project], { encoding: "utf8" });
    expect(okRun.status).toBe(0);
    const json = JSON.parse(okRun.stdout);
    expect(json.found).toBe(false);
    expect(json.design.adversarial_review.command).toBe("");

    const missingArg = spawnSync(process.execPath, [RESOLVE_SCRIPT], { encoding: "utf8" });
    expect(missingArg.status).toBe(1);
    expect(missingArg.stderr).toContain("Usage:");

    const badDir = spawnSync(
      process.execPath,
      [RESOLVE_SCRIPT, path.join(project, "does-not-exist")],
      { encoding: "utf8" },
    );
    expect(badDir.status).toBe(1);
    expect(badDir.stderr).toContain("Project directory not found");
  });
});
