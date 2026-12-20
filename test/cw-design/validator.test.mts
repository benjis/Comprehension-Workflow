import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { extractTitle, validateDraft } from "../../src/cw-design/validator.mts";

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

## Architecture & Data

\`\`\`ts
// Checks whether a request is permitted under the key's quota.
//   Input: apiKey = "api_123", nowMs = 1700000000000
//   Output: { allowed: true, remaining: 99 }
export function checkQuota(apiKey: string, nowMs: number): QuotaResult;
\`\`\`

### Blast Radius

- \`src/gateway/middleware.ts\` — invokes \`checkQuota\` before routing.
- \`.cw/state.json\` — no external state modified.

## Rules & Edge Cases

### Core Rules

- A depleted bucket must never allow a request before refill.

### Product Edge Cases

| Scenario / Condition | Expected Behavior |
| --- | --- |
| Unknown API key | Return HTTP 401 before consuming any bucket. |

## Assumptions & Trade-offs

### Assumptions

None — all prerequisites are explicitly locked by the spec.

### Irreversible Trade-offs

None — all decisions in this slice are reversible and fully specified.
`;

const VALID_ZH_DRAFT = `# 令牌桶限流器

## 目标与范围

在 HTTP 网关层按 API Key 执行请求配额限制。

## 用法

\`\`\`text
$ rate-limit check --key api_123
ALLOWED remaining=99
\`\`\`

## 架构与数据

\`\`\`ts
// 检查请求是否在配额内。
//   Input: apiKey = "api_123", nowMs = 1700000000000
//   Output: { allowed: true, remaining: 99 }
export function checkQuota(apiKey: string, nowMs: number): QuotaResult;
\`\`\`

### 影响范围

无 — 全新独立模块，不修改现有仓库文件。

## 规则与边界情况

### 核心规则

- 配额耗尽后在补充前绝不放行请求。

### 业务边界情况

无 — 所有对外可观测边界已由需求锁定。

## 假设与权衡

### 假设

无 — 所有前置条件均已明确。

### 不可逆权衡

无 — 本 slice 内所有决策均可逆。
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
  it("accepts a valid English draft with all required sections and subsections", () => {
    const result = validateDraft(VALID_EN_DRAFT, ".cw/slices/rate-limiter/design.md");
    expect(result.ok).toBe(true);
    expect(result.issues).toEqual([]);
    expect(extractTitle(VALID_EN_DRAFT)).toBe("Token Bucket Rate Limiter");
  });

  it("accepts a valid Chinese draft with Chinese headings and escape hatches", () => {
    const result = validateDraft(VALID_ZH_DRAFT, ".cw/slices/rate-limiter/design.md");
    expect(result.ok).toBe(true);
    expect(result.issues).toEqual([]);
    expect(extractTitle(VALID_ZH_DRAFT)).toBe("令牌桶限流器");
  });

  it("accepts optional conditional Security & Permissions and Migration & Rollback sections", () => {
    const withConditionals = VALID_EN_DRAFT.replace(
      "## Assumptions & Trade-offs",
      "### Security & Permissions\n\n- Only authenticated gateways may reset quotas.\n\n## Assumptions & Trade-offs",
    ).concat("\n### Migration & Rollback\n\n- Drop quota table to roll back.\n");

    const result = validateDraft(withConditionals, "design.md");
    expect(result.ok).toBe(true);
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
    const missingBlast = VALID_EN_DRAFT.replace(
      /### Blast Radius[\s\S]*?(?=## Rules & Edge Cases)/,
      "",
    );
    const resMissing = validateDraft(missingBlast, "design.md");
    expect(resMissing.ok).toBe(false);
    expect(resMissing.issues.some((i) => /Blast Radius|影响范围/.test(i.message))).toBe(true);

    const emptyBlast = VALID_EN_DRAFT.replace(
      /- `src\/gateway\/middleware\.ts`[\s\S]*?(?=## Rules & Edge Cases)/,
      "\n",
    );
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
    // Verify node can syntax-check without node_modules
    expect(() => execFileSync(process.execPath, ["--check", VALIDATE_SCRIPT])).not.toThrow();
  });
});
