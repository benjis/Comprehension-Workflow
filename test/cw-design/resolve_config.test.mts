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
        post_finish: {
          hooks: [],
        },
        locked_paths: [],
        test: {
          shuffle_command: "",
        },
        mutation: {
          command: "",
        },
      },
    });
  });

  it("falls back to empty commands and empty post_finish.hooks when .cw/config.yaml has empty or commented values", () => {
    const parsed = parseCwConfigYaml(`
# Project-level CW runner config
design:
  adversarial_review:
    command: ""   # Empty -> host read-only sub-agent
build:
  verifier:
    command: ''   # Reserved
  post_finish:
    hooks: []
`);

    expect(parsed.design.adversarial_review.command).toBe("");
    expect(parsed.build.verifier.command).toBe("");
    expect(parsed.build.post_finish.hooks).toEqual([]);
  });

  it("parses build.post_finish.hooks block sequences, inline arrays, quotes, and sibling key isolation", () => {
    const blockParsed = parseCwConfigYaml(`
build:
  verifier:
    command: ""
  post_finish:
    hooks:
      - "codegraph index" # trailing comment
      - 'git add .cw/ && git commit -m "chore(cw): finish $CW_SLICE_ID"'
      - "echo \\"quoted: #1\\" && echo 'a\\\\b'"
      - ""
    other_list:
      - "must-not-be-included"
  extra_key:
    hooks:
      - "also-ignored"
`);

    expect(blockParsed.build.post_finish.hooks).toEqual([
      "codegraph index",
      'git add .cw/ && git commit -m "chore(cw): finish $CW_SLICE_ID"',
      "echo \"quoted: #1\" && echo 'a\\b'",
    ]);

    const inlineParsed = parseCwConfigYaml(`
build:
  post_finish:
    hooks: ["codegraph index", 'echo "a, b # c"', "   "] # inline comment
`);
    expect(inlineParsed.build.post_finish.hooks).toEqual(["codegraph index", 'echo "a, b # c"']);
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

  it("parses build.locked_paths, build.test.shuffle_command, and build.mutation.command", () => {
    const parsed = parseCwConfigYaml(`
build:
  locked_paths:
    - "config/routes.rb"
    - 'db/schema.rb'
  test:
    shuffle_command: "bundle exec rspec --order random"
  mutation:
    command: "npm run test:mutation:diff"
    unknown_key: "must-not-overwrite"
`);

    expect(parsed.build.locked_paths).toEqual(["config/routes.rb", "db/schema.rb"]);
    expect(parsed.build.test.shuffle_command).toBe("bundle exec rspec --order random");
    expect(parsed.build.mutation.command).toBe("npm run test:mutation:diff");

    const inlineParsed = parseCwConfigYaml(`
build:
  locked_paths: ["go.mod", "Cargo.toml"]
`);
    expect(inlineParsed.build.locked_paths).toEqual(["go.mod", "Cargo.toml"]);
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
