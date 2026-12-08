# Personal Comprehension Policy

A developer can keep their Design, Implementation, and Walkthrough preferences in a Markdown directory they own. The supplied standards apply by default. The separate Workflow Project Policy governs review focus and explanation depth for its recorded targets.

## Configure the directory

Set `CW_PERSONAL_POLICY_DIR` in the environment of the coding agent or its command runner. A terminal example for a project using a folder outside the checkout is shown below.

```sh
export CW_PERSONAL_POLICY_DIR="/absolute/path/to/my-comprehension-policy"
```

An absolute path works across projects and worktrees. A relative path is resolved from the target project passed to the CLI. For project-specific use, set the variable in that project's runner or pass it with each policy query. A project instruction can document the path that the agent should pass. The mechanism works with any agent that can run the Artifact CLI.

Set the path to a directory that contains `policies/`. Save preferences as UTF-8 Markdown. The developer can add, edit, or delete policy files manually. A README can describe the package and index the files. The workflow reads the applicable files in place.

## Load preferences on entry to a phase

Within Workflow, use `comprehension-artifacts --project PROJECT --slice SLICE` before the subcommands below. For an ordinary walkthrough, use `ruby <skill-root>/runtime/bin/comprehension-personal-policy --project PROJECT` followed directly by `walkthrough`, `propose`, or `apply` and any arguments. Use `bin/comprehension-personal-policy` from a development checkout. The standalone entry needs no slice.

| Phase | Command | Files read when present, in order |
| --- | --- | --- |
| Design or revision | `personal-policy design` | `policies/design.md` |
| Implementation or repair | `personal-policy implementation ruby` | `policies/implementation.md`, `policies/ruby.md` |
| Implementation across Ruby and JavaScript | `personal-policy implementation ruby javascript` | `policies/implementation.md`, `policies/ruby.md`, `policies/javascript.md` |
| On-demand Walkthrough | `personal-policy walkthrough` | `policies/walkthrough.md` |

Use lowercase language names such as `ruby`, `javascript`, or `c-sharp`. Pass one name for each language the slice will change. Omit the names when only the general implementation policy applies. The CLI returns a JSON list of the selected files with their `path` and `content`. Apply the returned Markdown before drafting or changing code. Read each phase's current preferences on entry or resume. Requirements, Test Preparation, and Verification use their established instructions and the approved contract.

Walkthrough preferences can include language-specific notes scoped within `walkthrough.md`. Separate language filenames such as `ruby.md` remain implementation guidance. Read the Walkthrough preferences before explaining source.

An unset variable or an absent applicable file yields no preferences for that part of the phase. Use the workflow defaults without prompting. If a configured package or selected file cannot be read, report the diagnostic and say the phase is using the defaults. The selection commands only read files. Personal preferences are separate from persisted review records and the Project Policy snapshot.

## Resolve conflicts

Apply instructions in this order.

1. Approved behavioral requirements and required workflow guarantees.
2. Human-approved design decisions and interfaces.
3. Applicable project engineering requirements and constraints.
4. Personal comprehension preferences.
5. Default stylistic guidance.

A personal preference can change presentation or choose among compatible implementation details. Preserve the higher-priority requirement if a preference materially conflicts. Tell the developer which preference conflicts, cite the approved contract or required check, and ask for a decision before applying any change to that contract. For example, if the Approved Design returns a status and fee in a result record, keep that interface even if the personal policy prefers a nullable fee. Use the existing Design Defect and review process if a significant approved decision needs to change.

## Grow a Personal Policy

Use this procedure after a verified refinement, after Design Approval, or during an on-demand Walkthrough when developer feedback reveals a reusable preference. Design feedback may concern skeletons, data shapes, terminology, or explanation depth. Refinement feedback may concern names, business branching, state changes, or abstractions. Walkthrough feedback may concern examples, trace depth, or how to introduce unfamiliar concepts. A typo, project lint rule, already covered preference, or one-off domain decision usually needs no proposal.

1. Read the relevant existing policy. Check for overlap, contradictions, and an existing rule that can express the preference with a small edit. Keep the approved behavior, interfaces, verification requirements, and project rules authoritative.
2. Choose one target file. Use Add for a new preference, Clarify for more precise wording, Replace when the developer changes a preference, Consolidate for overlapping rules, or Retire when the developer approves removing an obsolete rule. Keep unrelated Markdown intact and use a short reason or example when useful.
3. Run `personal-policy propose` with a JSON object containing `target` such as `policies/design.md`, `operation` (`add`, `clarify`, `replace`, `consolidate`, or `retire`), and `content` containing the full proposed Markdown. The CLI returns the exact before and after text, resolved path, and `approval_sha256`. The proposal does not write files. Show the developer the target, reason, and proposed diff. Keep proposals in the conversation or a private temporary location.
4. Offer **Accept**, **Edit / Clarify**, or **Decline**. After an edit, present a fresh proposal for acceptance. After explicit acceptance of the shown edit, run `personal-policy apply APPROVED_SHA256` with the original proposal JSON. The digest binds the text to the resolved path. The command verifies what it was given, so the agent must obtain the developer's actual decision. Silence, Design Approval, accepting a source refinement, and passing tests supply no policy edit authorization. Decline leaves the file as it was. Any decision can be handled independently of Design Approval or Finish.
5. Check the returned status. If the file or configured path changed, preserve the current contents and offer a reconciled proposal for fresh acceptance. If a write fails, report the error and retain the proposed change for the developer. Use only the approved target and leave personal files uncommitted.

If the package is absent, continue with defaults. Explain how to configure it only when the developer asks to retain a preference. The developer creates and owns the directory. Keep it outside the public Workflow checkout and outside the implementation's checked source scope. Prefer a location outside the target checkout. A project-local file is supported when it is outside candidate scope. `apply` refuses an overlapping path so it cannot invalidate an existing Source Identity or change a checked input.
