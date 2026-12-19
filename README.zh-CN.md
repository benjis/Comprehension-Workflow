# Comprehension Workflow

[English](README.md) · **简体中文**

**跟上 AI 的开发速度，同时牢牢掌控你的代码库。**

AI Agent 五分钟就能写出上千行代码——但你可能要花两个小时去弄清楚：它到底改了什么、偷偷做了哪些假设、这些测试到底有没有测到核心逻辑。

**Comprehension Workflow（CW）** 用一套轻量的工程流程解决这个问题：动手写代码前，先让 AI 给你一页短而清楚的设计稿；你点头后，它再去独立分支上实现、写测试，并由另一个独立的 AI 验证；最后你可以像打断点调试一样，一步步看懂它到底改了什么。**整个过程你只需要点两次头：开工前批设计，验收后看结果。**

---

## 30 秒上手

**环境要求：** Git 与 Ruby 3.3+（只用标准库，**零外部 Gem 依赖**）。如果通过 `npx skills add` 安装，还需要 Node.js 22.20+，搭配任意支持 Skill/插件的 Coding Agent（Codex、Claude Code、OpenCode 或 DeepSeek Harness）。

<details>
<summary>缺少 Ruby 3.3+？（1 分钟配置）</summary>

- **macOS（Homebrew）**：`brew install ruby`（安装后确保 Homebrew 的 Ruby 在 `PATH` 前列）
- **macOS / Linux / WSL（[mise](https://mise.jdx.dev/)）**：`mise use -g ruby@3.3`
- **验证**：运行 `ruby -v`，确认输出 `ruby 3.3.x` 或更高版本

</details>

### 安装

```bash
npx skills add benjis/Comprehension-Workflow --skill cw
```

<details>
<summary>更多安装方式（全局安装、指定 Agent、锁定版本、DeepSeek Harness）</summary>

- **全局安装**（所有项目通用）：`npx skills add benjis/Comprehension-Workflow --skill cw --global`
- **指定 Agent**（如 `codex`、`claude-code`、`opencode`）：`npx skills add benjis/Comprehension-Workflow --skill cw --agent codex`
- **锁定发布版本**：`npx skills add benjis/Comprehension-Workflow@v0.6.5 --skill cw`
- **本地仓库安装**：`npx skills add /path/to/Comprehension-Workflow --skill cw`
- **DeepSeek Harness（DSH）**：
  - CLI：`dsh plugin add dsh-comprehension-workflow`
  - 桌面端：**Settings → Plugins → Add plugin** → 输入 `dsh-comprehension-workflow`

</details>

### 马上试试

开启新的 Agent 会话，选一个入口直接运行：

```text
# 零准备成本：在任意仓库里直接看懂一段代码
$cw walkthrough PaymentProcessor#process
$cw walkthrough staged diff

# 或者完整交付一个小功能
$cw design 实现幂等退款
```

*（Codex 用 `$cw`，Claude Code 用 `/cw`，OpenCode 用 `@cw`，DSH 或其他 Agent 直接输入 `cw ...` 即可。运行 `cw version` 可查看当前版本。）*

---

## 工作流程

```mermaid
flowchart TD
    design["设计"] --> design_review{"1. 人工批设计"}
    design_review -->|提意见| design
    design_review -->|批准| requirement_extraction

    subgraph autonomous["批准后自动执行"]
        requirement_extraction["拆解需求"] --> test_preparation["准备验收测试"]
        test_preparation --> implementation["TDD 实现"]
        implementation --> verification["独立验证"]
    end

    verification -->|修复| implementation
    verification -->|设计有问题| design
    verification -->|通过| verified_review{"2. 人工看结果"}
    verified_review -.-> walkthrough["断点式导读（可选）"]
    walkthrough -.->|返回| verified_review
    verified_review -->|继续打磨| implementation
    verified_review -->|完成| complete(["已完成"])

    design_review -.-> learning["cw learn（可选）"]
    verified_review -.-> learning
    walkthrough -.-> learning
```

1. **先对齐设计。** Agent 写一份简短的 Markdown 设计稿（`v1.md`）。你可以直接改文件、提意见（多轮修改自动附精确 `diff`），或者回复 `Approve` 锁定需求。
2. **自动实现与验证。** 批准后你不用插手：Agent 自动拆需求、先写测试、在独立分支上按 TDD 写代码，再交给另一个独立的验证器对照设计稿和真实测试日志逐项核查。
3. **带完整证据审阅。** 验证通过后，CW 会自动生成一份最终设计文档（`build-design.md`），写明对应哪个 Commit、和原设计相比改了什么、每条需求有没有测试覆盖。
4. **看懂、打磨、记偏好或归档。** 你可以用 `cw walkthrough` 看懂核心改动，用 `cw implement` 继续打磨（改完会自动重验），用 `cw learn` 记住你的偏好，或者回复 `Finish` 完成（可选择把 `build-design.md` 导出到 `docs/designs/<slice-id>.md` 随 PR 提交）。

---

## 为什么好用

### 1. 设计稿一页半看完，验收后自动出最终版文档
- **不写长篇大论。** 每份设计稿都控制在大约一页半，只把最需要你拍板的 4 件事放在明面上：要做什么、怎么用、有哪些硬规则、做了哪些假设和取舍。
- **你可以不看，AI 不能不守。** 不需要你操心的细节（比如“不做什么”、防御性测试清单、可逆的小实现选择）全部折叠在 `<details>` 里。审阅时可以跳过，但 AI 实现时必须遵守。
- **自动产出最终设计文档。** 每次验证通过后，CW 都会重读真实代码生成 `build-design.md`——标出最终 Commit、与原设计的差异（即使没偏差也会明确写明），以及每条需求对应的测试覆盖情况。`Finish` 时可以把这份文档导出到 `docs/designs/<slice-id>.md` 入库，而 `.comprehension-workflow/` 里的过程日志依然留在本地不进 Git。

### 2. 让第二个 AI 检查第一个 AI 的活
- **验收测试 + 公开接口单元测试。** 端到端测试守住功能契约；每个新增的业务逻辑类都要配独立的单元测试，而且只测公开方法，方便以后重构。
- **打破“自己写、自己测、自己宣布通过”。** 独立验证器直接对照锁定的设计稿、真实 Commit 和测试日志核查。只有验证通过的结果，才会交到你手上。

### 3. 像打断点一样看懂代码（`cw walkthrough`）
- **对话里直接讲，一屏左右看完。** 不会逐行翻译代码，也不会往仓库里乱写文档。`cw walkthrough <目标>` 会挑出 3–5 个关键位置，用一张表展示数据怎么一步步变化，给出 15–30 行带行内注释的核心代码片段，最后附 2–3 个可以继续追问的点。
- **尽量用真实运行数据说话。** 只要仓库里有可跑的测试，CW 会静默借壳跑一条代表性测试采集真实数据，结束后自动把工作区完全回滚。实在跑不了测试时，会在开头明明白白告诉你“这是纯静态分析”，不会拿猜测冒充实测。详见[源码导读指南](skills/cw/references/walkthrough/walkthrough.md)。

### 4. 越用越懂你的偏好（`cw learn`）
- **纯 Markdown，看得懂也改得了。** 你的偏好保存在 `~/.config/comprehension-workflow/`（也可用 `CW_PERSONAL_POLICY_DIR` 自定义），随时可以自己打开编辑。
- **说一句就能沉淀。** 审阅或看代码时，发现值得下次继续遵守的习惯，一句 `cw learn` 就能生成带精确 `diff -u` 的修改提案。只有你明确确认后才会写入，下一个功能自动生效。详见[策略指南](skills/cw/references/personal-comprehension-policy.md)。

---

## 实战案例

以下是用 CW 在 [Comprehension-Code](https://github.com/benjis/Comprehension-Code) 中完成 **Ticket 06（双语 Onboarding）** 的真实过程：

1. **设计对齐（你来把关）：**
   > **你：** `$cw design Add bilingual (en/zh) onboarding support and fix multi-line code indentation`  
   > **CW：** 写出 `versions/v1/v1.md`，停下来等你审核。  
   > **你：** `Feedback: 在 Usage 里补一个终端实际渲染示例，另外把 OnboardCommand#initialize 的参数控制在 5 个以内。`  
   > **CW：** 修订成 `v2.md`，并列出精确 diff。  
   > **你（可选）：** `$cw learn CLI 切片的设计稿必须在 Usage 中给出具体的终端渲染示例。`  
   > **你：** `Approve`

2. **实现与验证（自动完成）：**
   CW 拆解需求（`BR-001`–`BR-010`）、先写验收测试和单元测试、在独立分支按 TDD 实现并提交，再交给独立验证器核查。验证通过后，自动生成最终设计文档 `build-design.md`，停下来等你验收。

3. **看懂、打磨、沉淀或完成（你来拍板）：**
   - **看代码：** 运行 `$cw walkthrough OnboardCommand#call`，直接顺着关键断点看懂逻辑。
   - **打磨细节：** 运行 `$cw implement 将语言文件重命名为 ruby_v1_zh.yml`，改完自动重跑独立验证。
   - **沉淀偏好：** 用 `$cw learn` 记住你的阅读习惯（下图是早期 `v0.6.1` 用 `cw learn` 定制行内注释的效果，该风格后来已成为内置默认）：

   ![cw learn 学习前后的源码导读对比](images/walkthrough-before-after.png)

   - **归档完成：** 满意后回复 `Finish`（可同时把 `build-design.md` 导出到 `docs/designs/`）。

---

## 什么时候适合用 CW

CW 专注把**范围清楚的小功能**做成**好理解、有验证的代码**，不替代你平时的需求讨论或拆任务。

- **最适合**：边界清楚、一次能完整看完并拍板的小功能。
- **没必要走全流程**：改一两行的小修小补直接改；特别大的需求先拆成几个小切片。

---

## 命令速查

| 命令 | 用途 |
| --- | --- |
| `cw` / `cw status` | 查看当前进度、可用操作、测试证据与 `build_design` 状态。 |
| `cw design [目标]` | 开启新功能，或继续起草、修改、审核当前设计稿。 |
| `cw implement [改进内容]` | 继续自动实现/验证，或对已验证代码做打磨并重跑验证。 |
| `cw walkthrough [目标]` | 断点式代码导读（支持当前功能、文件、方法、Commit 或 Diff）。 |
| `cw learn <反馈>` | 把你的偏好变成带精确 diff 的策略更新提案。 |
| `cw policy [阶段]` | 查看当前生效的偏好文件与规则。 |
| `cw policy init` | 初始化默认个人偏好目录和示例文件。 |
| `cw version` | 查看当前安装的 CW 版本号。 |

底层 Ruby CLI 用法见[交互指南](skills/cw/references/interaction.md)。

---

## 配套项目：Comprehension-Code

希望 AI 从第一行代码就按你喜欢的 Ruby 风格写？可以配合 **[Comprehension-Code](https://github.com/benjis/Comprehension-Code)**——做几道简短的风格二选题，就能生成可读性策略和 Linter 配置，直接放进 CW 的策略目录。

---

## 开发与打包

在独立测试项目里试用你的本地改动（含未提交变更）：

```bash
bin/dev-install ~/Sources/example-project
cat ~/Sources/example-project/.agents/skills/cw-dev/DEV-BUILD
bin/dev-uninstall ~/Sources/example-project
```

同步 `VERSION`、`CHANGELOG.md` 与 `SHA256SUMS`，并校验单源 `skills/cw/` 发布包：

```bash
ruby bin/release --build
ruby bin/release --check
```

工作流过程文件保存在目标项目的 `.comprehension-workflow/` 下（默认 Git 忽略）。

---

## 相关研究与背景

CW 来自日常工程实践，不是论文复现项目。但做着做着，发现里面很多思路和 2026 年的几篇 AI 编程研究不谋而合，也有一些地方刻意选了更实用的做法：

| CW 做法 | 相关研究（2026） | 一句话异同 |
| --- | --- | --- |
| **一页半设计稿、折叠细节、强制生成 `build-design.md`** | • Tavantzis 等，[*Cognitive Debt in the GenAI Era*](https://arxiv.org/abs/2610.37888)（`arXiv:2610.37888`）<br>• Mitchell 等，[*AI Agents Push Humans Out of the Loop*](https://arxiv.org/abs/2608.23642)（`arXiv:2608.23642`） | 用小切片、理解门禁和分层信息展示，减轻“代码跑通了但人看不懂”的认知负债，避免审核流于形式。 |
| **SHA-256 锁定设计稿 + 独立验证器硬门禁** | • Cannavale 等，[*Specification-Driven Governance for Fairness-by-Design in Agentic Software Engineering*](https://arxiv.org/abs/2611.03231)（`arXiv:2611.03231`） | 论文指出“写了规约不等于 AI 会自动遵守”；CW 直接在流程上卡死——没有独立验证通过和最新 `build-design.md` 就不能完成归档。 |
| **借壳真实测试采集运行数据来做导读** | • Vineis 等，[*Explaining AI Agents Through Execution Traces*](https://arxiv.org/abs/2609.06063)（`arXiv:2609.06063`） | 同样靠真实执行记录防止瞎编；CW 把对象从 Agent 日志延伸到了**你的业务代码本身**，用完自动回滚仓库。 |
| **须经人工批准的 `cw learn` 策略沉淀** | • Yan 等，[*From Watching to Steering (VibeTrace)*](https://arxiv.org/abs/2611.04466)（`arXiv:2611.04466`） | 都是“观察 → 干预 → 改进”的循环，但 CW 不让 AI 偷偷改规则，必须先把 `diff -u` 给你看、点头后才写入。 |

## 反馈与开源协议

欢迎在 [GitHub Issues](https://github.com/benjis/Comprehension-Workflow/issues) 提建议和问题。  
本项目基于 [MIT License](LICENSE.md) 开源。
