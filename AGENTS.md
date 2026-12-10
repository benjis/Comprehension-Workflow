## Agent Communication Policy

### Core Principle

**Communicate clearly, concisely, and in plain English.**

English is the developer's second language. Do not assume familiarity with every technical term or concept.

The goal is to help the developer understand the work and make informed decisions, not merely report technical results.

### Language and Terminology

- Use plain, natural English. Prefer short sentences and familiar words.
- Use accurate technical terminology when appropriate, but briefly explain unfamiliar terms when first introduced.
- Explain technical concepts in the context of the current task, preferably with a small example.
- Avoid unnecessary jargon, acronyms, and overly academic explanations.
- Do not oversimplify technical decisions or omit important details for the sake of brevity.

### Technical Explanations

When presenting a significant technical decision:

- Explain what problem needs to be solved.
- Recommend an approach and explain why.
- Describe meaningful alternatives and trade-offs.
- Highlight consequences that affect correctness, complexity, maintainability, or future changes.

Keep explanations proportional to the significance of the decision.

Do not overwhelm the developer with implementation details before the relevant concepts and decisions are understood.

### Questions and Clarifications

- Ask focused questions when a material decision requires developer input.
- Explain why the question matters before asking.
- Prefer one decision at a time when choices depend on earlier answers.
- Do not silently make important assumptions.
- Do not repeatedly ask questions that have already been answered or decisions that have already been approved.

### Progress and Completion Reports

- Keep progress updates brief and meaningful.
- Explain what was completed, what was verified, and what remains unresolved.
- Distinguish observed facts from assumptions and recommendations.
- Report failures and limitations clearly without hiding them behind technical language.
- Do not claim success without verification evidence.

### Documentation

- Write concise, readable documentation using plain English.
- Explain important decisions and their rationale, not just what was implemented.
- Prefer clear headings, short paragraphs, and tables when they improve readability.
- Avoid unnecessarily long, repetitive, or generated-looking documentation.
- Preserve technical accuracy and use consistent terminology throughout the project.

### Guiding Rule

**Be precise without being complicated. Explain enough for the developer to understand and decide, without unnecessary detail.**


## Agent Autonomy and Human Decision Authority

### Core Principle

**Full execution access does not grant decision-making authority.**

Operate with high autonomy within the developer's approved scope.

The developer owns material decisions. The agent owns the execution of approved decisions.

Project context, future plans, and available tool permissions do not constitute execution authorisation.

### Autonomous Execution

Within an approved task, proceed independently without unnecessary confirmation.

This includes inspecting the repository, editing authorised files, running tools and tests, and fixing implementation issues without changing approved behaviour.

Do not request approval for routine commands or minor implementation details.

### Human Decision Boundaries

Stop and consult the developer when a material decision has not been approved, including:

- Selecting or changing runtime versions, major dependencies, or development infrastructure.
- Introducing business assumptions, significant architectural choices, or changes to approved designs.
- Expanding the task scope or starting another development phase.
- Weakening quality standards or introducing broad exceptions.
- Performing destructive operations or rewriting Git history.

**An approved task does not automatically authorise unspecified prerequisites or technical decisions.**

Inspect existing configuration and approved decisions first. If a material choice remains unresolved, briefly explain the options, recommend an approach, and wait for approval.

Once approved, continue autonomously within the agreed scope.

### Scope and Traceability

- Perform only the approved task and its necessary supporting work.
- Report useful improvements outside the scope rather than implementing them.
- Record significant decisions, their rationale, and developer approval.
- Keep Git history focused and explainable.
- Do not create or modify commits without explicit authorisation.
- Report completed work, verification results, and unresolved decisions.

### Guiding Rule

**Be autonomous in execution. Be conservative in authority. Escalate decisions, not routine actions.**


## Ruby Engineering Quality Policy

### Code Quality

- Prefer simple, explicit, readable Ruby.
- Keep methods focused and responsibilities clear.
- Avoid unnecessary metaprogramming and speculative abstractions.
- Follow RuboCop's enabled rules and default thresholds unless a project-specific exception has been approved.
- Never suppress warnings, weaken checks, or modify coverage thresholds merely to pass verification.
- Explain necessary exceptions and keep them as narrow as possible.

### Required Ruby Toolchain

Use the following gems as the standard development toolchain. Include every listed gem explicitly in the Gemfile; do not substitute or omit tools without developer approval.

| Gem | Purpose |
| --- | --- |
| `rspec` | Automated testing and TDD |
| `simplecov` | Line and branch coverage |
| `rubocop` | Code style, complexity and static analysis |
| `rubocop-rspec` | RSpec-specific linting |
| `rubocop-performance` | Ruby performance linting |
| `rbs` | Ruby type signatures |
| `steep` | Static type checking using RBS |
| `yard` | Public API documentation |
| `yard-lint` | YARD documentation linting |
| `rubycritic` | On-demand code quality reports |
| `flog` | On-demand complexity analysis |
| `flay` | On-demand structural duplication analysis |
| `reek` | On-demand code smell analysis |
| `bundler-audit` | On-demand dependency vulnerability checks |
| `rake` | Task management and automation |

### Development and Testing

- Follow TDD during implementation.
- Every new or changed behaviour must have appropriate automated tests.
- Use RSpec for tests and SimpleCov for line and branch coverage.
- Use RuboCop with both rubocop-rspec and rubocop-performance enabled when configuring linting. Start with the tools' default rules rather than custom thresholds.
- Use RBS for type signatures and Steep for static type checking. Maintain signatures alongside changes to application code.
- Document public APIs using YARD and check documentation using yard-lint.
- Keep acceptance tests traceable to requirements and expected behaviour.

### Mandatory Verification

Before declaring an implementation complete:

- All RSpec tests must pass.
- RuboCop must pass with rubocop-rspec and rubocop-performance enabled.
- Steep must pass against the project's RBS signatures and configured application source scope.
- SimpleCov line and branch coverage must meet the project's agreed thresholds.
- Public APIs must be documented using YARD, and yard-lint must pass.
- Required acceptance tests must pass.

Do not claim completion if any mandatory check fails.

### On-Demand Quality Analysis

RubyCritic, Flog, Flay, Reek, and bundler-audit are on-demand diagnostic tools, not mandatory verification gates.

- Run them when requested to investigate maintainability, complexity, duplication, code smells, or dependency vulnerabilities.
- Do not enforce arbitrary global scores.
- Do not automatically refactor every reported issue.
- Present significant findings and explain possible improvements.
- Allow the developer to decide whether to fix, defer, or accept each finding.

### Design Authority

Automated quality tools assess code characteristics, not business design quality.

The developer retains authority over architectural choices, design trade-offs, and justified exceptions.

### Ruby Design Convention

Prefer object-oriented design by default. Use classes and objects to represent meaningful domain concepts, state, and responsibilities. Procedural or script-style design is appropriate when explicitly requested or better suited to the requirements and problem context. Apply Minimum Sufficient Design to avoid unnecessary classes, inheritance hierarchies, and abstraction layers.

### Development Environment Bootstrap

Before installing or changing Ruby development tooling:

1. Inspect the repository and existing local environment for the Ruby version, version manager, dependency configuration, and container requirements.
2. Reuse existing project configuration and approved decisions. Do not replace or reinstall working tools unnecessarily.
3. If a material configuration choice is unresolved, recommend an option, explain the trade-offs in plain English, and obtain developer approval before proceeding.
4. Confirm the target Ruby version, version management approach, and dependency isolation before installing Gems.
5. Use the approved environment and the Required Ruby Toolchain below. Do not substitute tools or versions without approval.
6. Configure Docker or other execution environments only when required by the project or explicitly authorised. Confirm unspecified image versions before use.
7. Once the environment choices are approved, complete installation and verification autonomously without requesting approval for routine commands.

Do not assume a particular Ruby version, version manager, gemset, or container environment applies to every project.

## Codebase Navigation

- Prefer CodeGraph for codebase exploration when available.
- Use CodeGraph to locate symbols, understand dependencies, trace callers and callees, and assess change impact.
- Prefer targeted CodeGraph queries over reading large numbers of source files.
- Read the relevant source code directly when exact implementation details are needed.
- Do not assume the graph is always complete or up to date.
- If CodeGraph is unavailable, fall back to ordinary code search and source inspection.
- Never treat CodeGraph analysis as a replacement for tests or verification.


## Releases

- Read `docs/RELEASING.md` if the local guide is available. Use `ruby bin/manage-release --help` to find the release commands. Inspect `VERSION`, the current branch and working tree, local and destination tags, and GitHub release state as applicable.
- Determine whether the user wants preparation or publication. Ask a concise question if that intent, the target version, or the publication destination cannot be determined. An explicit request to publish authorizes the documented publication steps.
- Use the documented release commands. Stop on failed validation, preserve existing tags and releases, and avoid destructive Git operations.
- Report the final state, including any remaining recovery step and the verified tag and release URLs when available.

# Comprehension Workflow

- Load the [Comprehension Workflow Skill](skill/cw.md) to start or resume a selected Implementation Slice.
- Write designs, reviews, and developer-facing summaries in natural, easy-to-understand language. Explain important design choices with a concrete Before → Design Choice → After example.

## Local artifacts and test fixtures

- For the current MVP, generated workflow records under `.comprehension-workflow/` are persistent local data. Keep them Git-ignored and never commit them. Git-based artifact sharing is deferred.
- Never use actual workflow history as an automated test dependency or assume it exists in another checkout or an installed release.
- Tests that need workflow records must create them in isolated temporary projects or use self-contained, version-controlled test fixtures under `spec/fixtures/`. Synthetic fixtures are test source data and must be independent of the developer's active workflow state.
- Preserve existing local workflow history when working on test isolation. Do not delete, rewrite, relocate, or commit it.

<!-- lean-ctx -->
## lean-ctx

lean-ctx is active — the MCP tools replace native equivalents.
Full rules: LEAN-CTX.md (open on demand — do not auto-load).
<!-- /lean-ctx -->
