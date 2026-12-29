import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import {
  extractTitle,
  validateBlastRadiusPathToken,
  validateDraft,
} from "../../src/cw-design/validator.mts";

const VALIDATE_SCRIPT = path.resolve("skills/cw-design/scripts/validate_draft.mjs");

const VALID_EN_DRAFT = `# Token Bucket Rate Limiter

## Goal & Scope

Enforce per-API-key request quotas at the HTTP gateway.

<details>
<summary>Agent Guardrails: Out of Scope / Non-Goals (Not Required for Human Review)</summary>

- Billing integration is out of scope.

</details>

## Usage

\`\`\`text
$ rate-limit check --key api_123
ALLOWED remaining=99
\`\`\`

## Business Rules

> Caution: Core business laws and edge cases below—if anything looks wrong, push back here before continuing.

### Core Rules

- A depleted bucket must never allow a request before refill.

### Product Edge Cases

| Scenario / Condition | Expected Behavior |
| --- | --- |
| Unknown API key | Return HTTP 401 before consuming any bucket. |

## Assumptions & Trade-offs

> Caution: Review these defaults and irreversible choices first—if you disagree, stop and push back before reading Architecture.

### Assumptions

None — all prerequisites are explicitly locked by the spec.

### Irreversible Trade-offs

None — all decisions in this slice are reversible and fully specified.

## Architecture & Data

\`\`\`ts
// Checks whether a request is permitted under the key's quota.
//   Input: apiKey = "api_123", nowMs = 1700000000000
//   Output: { allowed: true, remaining: 99 }
export function checkQuota(apiKey: string, nowMs: number): QuotaResult;
\`\`\`

### Blast Radius

- **Touch / Modify**
  - \`src/gateway/middleware.ts\` — invokes \`checkQuota\` before routing.
  - \`.cw/state.json\` — no external state modified.
`;

const VALID_ZH_DRAFT = `# 令牌桶限流器

## 目标与范围

在 HTTP 网关层按 API Key 执行请求配额限制。

## 用法

\`\`\`text
$ rate-limit check --key api_123
ALLOWED remaining=99
\`\`\`

## 核心业务逻辑

> Caution: Core business laws and edge cases below—if anything looks wrong, push back here before continuing.

### 核心规则

- 配额耗尽后在补充前绝不放行请求。

### 业务边界情况

无 — 所有对外可观测边界已由需求锁定。

## 前提与关键取舍

> Caution: Review these defaults and irreversible choices first—if you disagree, stop and push back before reading Architecture.

### 假设

无 — 所有前置条件均已明确。

### 不可逆取舍

无 — 本 slice 内所有决策均可逆。

## 架构与数据

\`\`\`ts
// 检查请求是否在配额内。
//   Input: apiKey = "api_123", nowMs = 1700000000000
//   Output: { allowed: true, remaining: 99 }
export function checkQuota(apiKey: string, nowMs: number): QuotaResult;
\`\`\`

### 影响范围

无 — 全新独立模块，不修改现有仓库文件。
`;

const LEGACY_V070_EN_DRAFT = `# Legacy Draft

## Goal & Scope

Old order test.

## Usage

\`\`\`text
$ demo
OK
\`\`\`

## Architecture & Data

### Blast Radius

None — greenfield module.

## Rules & Edge Cases

### Core Rules

- Must not fail silently.

### Product Edge Cases

None — covered above.

## Assumptions & Trade-offs

### Assumptions

None — locked by spec.

### Irreversible Trade-offs

None — all reversible.
`;

const tempDirs: string[] = [];

function makeTempDir(): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "cw-design-validate-"));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("validateDraft (unit)", () => {
  it("accepts a valid English draft in the v0.7.1 five-section order", () => {
    const result = validateDraft(VALID_EN_DRAFT, ".cw/slices/rate-limiter/design.md");
    expect(result.ok).toBe(true);
    expect(result.issues).toEqual([]);
    expect(extractTitle(VALID_EN_DRAFT)).toBe("Token Bucket Rate Limiter");
  });

  it("accepts a valid Chinese draft with v0.7.1 Chinese headings and escape hatches", () => {
    const result = validateDraft(VALID_ZH_DRAFT, ".cw/slices/rate-limiter/design.md");
    expect(result.ok).toBe(true);
    expect(result.issues).toEqual([]);
    expect(extractTitle(VALID_ZH_DRAFT)).toBe("令牌桶限流器");
  });

  it("accepts optional conditional Security & Permissions and Migration & Rollback sections", () => {
    const withConditionals = VALID_EN_DRAFT.replace(
      "## Assumptions & Trade-offs",
      "### Security & Permissions\n\n- Only authenticated gateways may reset quotas.\n\n## Assumptions & Trade-offs",
    ).replace(
      "## Architecture & Data",
      "### Migration & Rollback\n\n- Drop quota table to roll back.\n\n## Architecture & Data",
    );

    const result = validateDraft(withConditionals, "design.md");
    expect(result.ok).toBe(true);
  });

  it("accepts a pure visual/styling slice whose Usage section only contains N/A without a code block", () => {
    const visualOnlyDraft = VALID_EN_DRAFT.replace(
      /## Usage[\s\S]*?(?=## Business Rules)/,
      "## Usage\n\nN/A — pure CSS spacing update with no code or CLI interface.\n\n",
    );
    const result = validateDraft(visualOnlyDraft, "design.md");
    expect(result.ok).toBe(true);
    expect(result.issues).toEqual([]);
  });

  it("accepts Core Rules formatted as a numbered list or markdown table", () => {
    const withNumberedRules = VALID_EN_DRAFT.replace(
      "- A depleted bucket must never allow a request before refill.",
      "1. Never allow a request when the bucket is depleted.\n2. Refill strictly on monotonic time.",
    );
    expect(validateDraft(withNumberedRules, "design.md").ok).toBe(true);

    const withTableRules = VALID_EN_DRAFT.replace(
      "- A depleted bucket must never allow a request before refill.",
      "| ID | Rule | Requirement |\n| --- | --- | --- |\n| `[D1]` | Depleted bucket | Reject with HTTP 429 |",
    );
    expect(validateDraft(withTableRules, "design.md").ok).toBe(true);

    const withZhTableRules = VALID_ZH_DRAFT.replace(
      "- 配额耗尽后在补充前绝不放行请求。",
      "| 编号 | 规则 | 核心要求 |\n| --- | --- | --- |\n| `[D1]` | 配额耗尽拦截 | 配额耗尽后在补充前绝不放行请求。 |",
    );
    expect(validateDraft(withZhTableRules, "design.md").ok).toBe(true);
  });

  it("accepts emoji-grouped Blast Radius in full or partial subsets for EN and ZH drafts", () => {
    const withFullEmojiBlast = VALID_EN_DRAFT.replace(
      /- \*\*Touch \/ Modify\*\*[\s\S]*$/,
      [
        "- 🟢 **Added**",
        "  - `src/rate-limiter.mts` — token bucket implementation.",
        "- 🟡 **Modified**",
        "  - `src/gateway/middleware.ts` — invokes quota check.",
        "- 🔴 **Deleted**",
        "  - `src/legacy-limiter.mts` — superseded limiter.",
        "",
      ].join("\n"),
    );
    expect(validateDraft(withFullEmojiBlast, "design.md")).toEqual({ ok: true, issues: [] });

    const withPartialZhEmojiBlast = VALID_ZH_DRAFT.replace(
      "无 — 全新独立模块，不修改现有仓库文件。",
      [
        "- 🟢 **新增**",
        "  - `src/rate-limiter.mts` — 新增令牌桶实现。",
        "- 🟡 **修改**",
        "  - `src/gateway/middleware.ts` — 接入限流校验。",
      ].join("\n"),
    );
    expect(validateDraft(withPartialZhEmojiBlast, "design.md")).toEqual({ ok: true, issues: [] });
  });

  it("accepts a declarative slice with no code block in Architecture & Data", () => {
    const declarativeDraft = VALID_EN_DRAFT.replace(
      /## Architecture & Data[\s\S]*?(?=### Blast Radius)/,
      "## Architecture & Data\n\nPrompt-only update; no runtime code signatures changed.\n\n",
    );
    const result = validateDraft(declarativeDraft, "design.md");
    expect(result.ok).toBe(true);
  });

  it("rejects legacy v0.7.0 section order and legacy English heading Rules & Edge Cases", () => {
    const result = validateDraft(LEGACY_V070_EN_DRAFT, "design.md");
    expect(result.ok).toBe(false);
    expect(result.issues.some((i) => /Business Rules|核心业务逻辑/.test(i.message))).toBe(true);
    expect(result.issues.some((i) => i.line > 0 && /order/i.test(i.message))).toBe(true);
  });

  it("rejects legacy v0.7.0 Chinese headings (规则与边界情况, 假设与权衡, 不可逆权衡)", () => {
    const legacyZhDraft = VALID_ZH_DRAFT.replace("## 核心业务逻辑", "## 规则与边界情况")
      .replace("## 前提与关键取舍", "## 假设与权衡")
      .replace("### 不可逆取舍", "### 不可逆权衡");
    const result = validateDraft(legacyZhDraft, "design.md");
    expect(result.ok).toBe(false);
    expect(result.issues.some((i) => /核心业务逻辑/.test(i.message))).toBe(true);
    expect(result.issues.some((i) => /前提与关键取舍/.test(i.message))).toBe(true);
  });

  it("rejects legacy Chinese subsection 不可逆权衡 even when top-level heading is updated", () => {
    const legacySubDraft = VALID_ZH_DRAFT.replace("### 不可逆取舍", "### 不可逆权衡");
    const result = validateDraft(legacySubDraft, "design.md");
    expect(result.ok).toBe(false);
    expect(result.issues.some((i) => /不可逆取舍/.test(i.message))).toBe(true);
  });

  it("rejects empty content or missing leading H1 title", () => {
    const noTitle = VALID_EN_DRAFT.replace("# Token Bucket Rate Limiter\n", "");
    const result = validateDraft(noTitle, "design.md");
    expect(result.ok).toBe(false);
    expect(result.issues.some((i) => /H1/i.test(i.message))).toBe(true);
  });

  it("rejects out-of-order top-level H2 sections with line number", () => {
    const swapped = VALID_EN_DRAFT.replace("## Usage", "## TempUsage")
      .replace("## Goal & Scope", "## Usage")
      .replace("## TempUsage", "## Goal & Scope");
    const result = validateDraft(swapped, "design.md");
    expect(result.ok).toBe(false);
    expect(result.issues.some((i) => i.line > 0 && /order|missing/i.test(i.message))).toBe(true);
  });

  it("rejects missing or empty Blast Radius / 影响范围 subsection", () => {
    const missingBlast = VALID_EN_DRAFT.replace(/### Blast Radius[\s\S]*$/, "");
    const resMissing = validateDraft(missingBlast, "design.md");
    expect(resMissing.ok).toBe(false);
    expect(resMissing.issues.some((i) => /Blast Radius|影响范围/.test(i.message))).toBe(true);

    const emptyBlast = VALID_EN_DRAFT.replace(/- \*\*Touch \/ Modify\*\*[\s\S]*$/, "\n");
    const resEmpty = validateDraft(emptyBlast, "design.md");
    expect(resEmpty.ok).toBe(false);
    expect(resEmpty.issues.some((i) => /Blast Radius|影响范围/.test(i.message))).toBe(true);
  });

  it("rejects leftover {{...}} template placeholders and abstract skeleton placeholders", () => {
    const withPlaceholders = VALID_EN_DRAFT.replace(
      "Enforce per-API-key request quotas at the HTTP gateway.",
      "{{two_or_three_sentences_on_what_this_slice_delivers}}",
    ).replace('apiKey = "api_123"', "apiKey = <input>");
    const result = validateDraft(withPlaceholders, "design.md");
    expect(result.ok).toBe(false);
    expect(result.issues.some((i) => i.message.includes("{{"))).toBe(true);
    expect(result.issues.some((i) => i.message.includes("<input>"))).toBe(true);
  });

  it("rejects unbalanced <details> and <summary> tags", () => {
    const unclosed = VALID_EN_DRAFT.replace("</details>", "");
    const result = validateDraft(unclosed, "design.md");
    expect(result.ok).toBe(false);
    expect(result.issues.some((i) => /<details>/i.test(i.message))).toBe(true);
  });

  it("rejects invalid Mermaid reserved node IDs and unquoted special-character labels", () => {
    const badMermaid = VALID_EN_DRAFT.replace(
      "### Blast Radius",
      "```mermaid\nflowchart TD\n  start[Init] --> end[Importer#call()]\n```\n\n### Blast Radius",
    );
    const result = validateDraft(badMermaid, "design.md");
    expect(result.ok).toBe(false);
    expect(result.issues.some((i) => /mermaid/i.test(i.message))).toBe(true);
  });

  it("ignores ## / ### headings and <details> tags inside fenced code blocks", () => {
    const withCodeSample = VALID_EN_DRAFT.replace(
      "ALLOWED remaining=99",
      "ALLOWED remaining=99\n## Not A Real Section\n### Fake Subsection\n{{example}}\n<details>",
    );
    const result = validateDraft(withCodeSample, "design.md");
    expect(result.ok).toBe(true);
  });

  it("ignores {{...}} and <details> mentions inside inline backtick code spans", () => {
    const withInline = VALID_EN_DRAFT.replace(
      "Enforce per-API-key request quotas at the HTTP gateway.",
      "Enforce per-API-key request quotas (rejects `{{placeholder}}` and `<details>`).",
    );
    const result = validateDraft(withInline, "design.md");
    expect(result.ok).toBe(true);
  });

  it("validates individual Blast Radius path tokens for repo-relative POSIX paths and root extensionless files", () => {
    const validPaths = [
      "src/cw-design/validator.mts",
      "package.json",
      "Dockerfile",
      "Makefile",
      "LICENSE",
      "src/cw-design/",
      "test/cw-design/*.test.mts",
      ".cw/state.json",
    ];
    for (const candidate of validPaths) {
      expect(validateBlastRadiusPathToken(candidate), candidate).toBeNull();
    }

    const invalidPaths = [
      "",
      "   ",
      "src/a.ts, src/b.ts",
      "src/my file.ts",
      "/etc/hosts",
      "C:/foo.ts",
      "./src/foo.ts",
      "src\\foo.ts",
      "../foo.ts",
      "src/../foo.ts",
      "validator",
    ];
    for (const candidate of invalidPaths) {
      expect(validateBlastRadiusPathToken(candidate), candidate).not.toBeNull();
    }
  });

  it("accepts valid Blast Radius entries including root files, globs, dir prefixes, and trailing inline code", () => {
    const richBlast = VALID_EN_DRAFT.replace(
      /- \*\*Touch \/ Modify\*\*[\s\S]*$/,
      [
        "- 🟢 **Added**",
        "  - `Dockerfile` — container build definition.",
        "  - `Makefile` — task automation.",
        "  - `LICENSE` — license text.",
        "  - `package.json` — scripts.",
        "- 🟡 **Modified**",
        "  - `src/cw-design/` — validator directory.",
        "  - `test/cw-design/*.test.mts` — invokes `validateDraft`.",
        "",
      ].join("\n"),
    );
    expect(validateDraft(richBlast, "design.md")).toEqual({ ok: true, issues: [] });
  });

  it("rejects malformed Blast Radius entries (bare paths, numbered lists, code blocks, invalid paths, empty groups, and mixed escape hatch)", () => {
    const badEntries: Array<{ label: string; body: string; pattern: RegExp }> = [
      {
        label: "unbackticked bare path",
        body: "- 🟡 **Modified**\n  - src/foo.ts — missing backticks.",
        pattern: /backtick-wrapped/i,
      },
      {
        label: "bare path without bullet",
        body: "`src/foo.ts` — missing dash.",
        pattern: /unordered bullet|backtick-wrapped/i,
      },
      {
        label: "numbered list",
        body: "1. `src/foo.ts` — numbered item.",
        pattern: /unordered bullet|backtick-wrapped/i,
      },
      {
        label: "fenced code block inside Blast Radius",
        body: "```text\nsrc/foo.ts\n```",
        pattern: /code block/i,
      },
      {
        label: "plain description without path",
        body: "- 修改核心校验逻辑",
        pattern: /backtick-wrapped/i,
      },
      {
        label: "spaces or multiple paths inside single backtick",
        body: "- `src/a.ts, src/b.ts` — two paths.",
        pattern: /Invalid Blast Radius path/i,
      },
      {
        label: "parent traversal path",
        body: "- `../outside.ts` — traversal.",
        pattern: /Invalid Blast Radius path/i,
      },
      {
        label: "leading dot-slash path",
        body: "- `./src/foo.ts` — dot slash.",
        pattern: /Invalid Blast Radius path/i,
      },
      {
        label: "windows backslash path",
        body: "- `src\\foo.ts` — backslash.",
        pattern: /Invalid Blast Radius path/i,
      },
      {
        label: "bare word without slash or extension",
        body: "- `validator` — not a path.",
        pattern: /Invalid Blast Radius path/i,
      },
      {
        label: "group heading only with no path items",
        body: "- 🟡 **修改**",
        pattern: /Blast Radius|影响范围/i,
      },
      {
        label: "mixed greenfield escape hatch and file paths",
        body: "None — greenfield module.\n\n- 🟡 **Modified**\n  - `src/foo.ts` — conflicting entry.",
        pattern: /mix|greenfield|escape hatch/i,
      },
    ];

    for (const testCase of badEntries) {
      const draft = VALID_EN_DRAFT.replace(
        /- \*\*Touch \/ Modify\*\*[\s\S]*$/,
        `${testCase.body}\n`,
      );
      const result = validateDraft(draft, "design.md");
      expect(result.ok, testCase.label).toBe(false);
      expect(
        result.issues.some((issue) => testCase.pattern.test(issue.message)),
        `${testCase.label}: ${JSON.stringify(result.issues)}`,
      ).toBe(true);
    }
  });
});

describe("validate_draft.mjs (CLI acceptance)", () => {
  it("prints OK and exits 0 for a valid draft", () => {
    const dir = makeTempDir();
    const draftPath = path.join(dir, "design.md");
    fs.writeFileSync(draftPath, VALID_EN_DRAFT, "utf8");

    const proc = spawnSync(process.execPath, [VALIDATE_SCRIPT, draftPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    expect(proc.stdout.trim()).toBe(`[cw-design:validate] OK (${draftPath})`);
  });

  it("prints OK and exits 0 for a draft with 3-column table Core Rules and emoji-grouped Blast Radius", () => {
    const dir = makeTempDir();
    const draftPath = path.join(dir, "design.md");
    const polishedDraft = VALID_ZH_DRAFT.replace(
      "- 配额耗尽后在补充前绝不放行请求。",
      "| 编号 | 规则 | 核心要求 |\n| --- | --- | --- |\n| `[D1]` | 配额耗尽拦截 | 配额耗尽后在补充前绝不放行请求。 |",
    ).replace(
      "无 — 全新独立模块，不修改现有仓库文件。",
      "- 🟡 **修改**\n  - `src/gateway/middleware.ts` — 接入配额校验。\n- 🔴 **删除**\n  - `src/legacy-limiter.mts` — 移除旧限流器。",
    );
    fs.writeFileSync(draftPath, polishedDraft, "utf8");

    const proc = spawnSync(process.execPath, [VALIDATE_SCRIPT, draftPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(0);
    expect(proc.stdout.trim()).toBe(`[cw-design:validate] OK (${draftPath})`);
  });

  it("prints numbered line-specific errors to stderr and exits 1 for an invalid draft", () => {
    const dir = makeTempDir();
    const draftPath = path.join(dir, "design.md");
    fs.writeFileSync(
      draftPath,
      VALID_EN_DRAFT.replace(
        "Enforce per-API-key request quotas at the HTTP gateway.",
        "{{placeholder}}",
      ),
      "utf8",
    );

    const proc = spawnSync(process.execPath, [VALIDATE_SCRIPT, draftPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(1);
    expect(proc.stderr).toContain(`[cw-design:validate] FAILED (1 issue) in ${draftPath}:`);
    expect(proc.stderr).toMatch(/1\. Line \d+:/);
    expect(proc.stderr).toContain("Fix the issues above and re-run validate_draft.mjs.");
  });

  it("rejects legacy v0.7.0 draft via CLI and exits 1", () => {
    const dir = makeTempDir();
    const draftPath = path.join(dir, "design.md");
    fs.writeFileSync(draftPath, LEGACY_V070_EN_DRAFT, "utf8");

    const proc = spawnSync(process.execPath, [VALIDATE_SCRIPT, draftPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(1);
    expect(proc.stderr).toContain("Business Rules");
  });

  it("rejects invalid UTF-8 bytes and exits 1", () => {
    const dir = makeTempDir();
    const draftPath = path.join(dir, "design.md");
    fs.writeFileSync(draftPath, Buffer.from([0xff, 0xfe, 0x00, 0x01]));

    const proc = spawnSync(process.execPath, [VALIDATE_SCRIPT, draftPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(1);
    expect(proc.stderr).toMatch(/UTF-8/i);
  });

  it("rejects malformed Blast Radius paths via CLI with line numbers and exits 1", () => {
    const dir = makeTempDir();
    const draftPath = path.join(dir, "design.md");
    const badBlastDraft = VALID_EN_DRAFT.replace(
      /- \*\*Touch \/ Modify\*\*[\s\S]*$/,
      "- 🟡 **Modified**\n  - src/gateway/middleware.ts — missing backticks.\n  - `../outside.ts` — traversal.\n",
    );
    fs.writeFileSync(draftPath, badBlastDraft, "utf8");

    const proc = spawnSync(process.execPath, [VALIDATE_SCRIPT, draftPath], {
      encoding: "utf8",
    });
    expect(proc.status).toBe(1);
    expect(proc.stderr).toContain("FAILED (2 issues)");
    expect(proc.stderr).toContain("backtick-wrapped repo-relative POSIX path");
    expect(proc.stderr).toContain('Invalid Blast Radius path "../outside.ts"');
  });

  it("has zero external runtime imports in compiled .mjs scripts", () => {
    const scriptsDir = path.resolve("skills/cw-design/scripts");
    for (const name of ["validator.mjs", "validate_draft.mjs", "approve_design.mjs"]) {
      const source = fs.readFileSync(path.join(scriptsDir, name), "utf8");
      const imports = [...source.matchAll(/from\s+["']([^"']+)["']/g)].map((m) => m[1]);
      for (const spec of imports) {
        expect(spec.startsWith("node:") || spec.startsWith("./")).toBe(true);
      }
      expect(source).not.toMatch(/\bgit\b/);
    }
    expect(() => execFileSync(process.execPath, ["--check", VALIDATE_SCRIPT])).not.toThrow();
  });
});
