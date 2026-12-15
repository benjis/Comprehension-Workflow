# Personal Comprehension Policy

A developer can keep their Design, Implementation, and Walkthrough preferences in a Markdown directory they own. The supplied standards apply by default.

## Configure the directory

Ask for `cw init` to create the package under `~/.config/comprehension-workflow/`. It creates `policies/design.md`, `policies/implementation.md`, and `policies/walkthrough.md` with headings and preserves existing files. Later sessions on the same host discover that directory automatically. If it does not exist, the workflow uses the supplied defaults.

`CW_PERSONAL_POLICY_DIR` takes precedence when set in the agent's command environment. An absolute path works across projects and worktrees. A relative path is resolved from the target project. A separate directory can be set for each runner or project.

```sh
export CW_PERSONAL_POLICY_DIR="/absolute/path/to/my-comprehension-policy"
```

Use `cw policy` to see the path, its discovery source, which files apply, and configuration errors. Use `cw policy design`, `cw policy implementation ruby`, or `cw policy walkthrough` to see the corresponding rules. The developer may edit the Markdown directly.

To use policies without a slice, run the [Artifact CLI](interaction.md#read-the-route) with `--project PROJECT personal-policy` followed by `inspect [PHASE [LANGUAGE ...]]`, `init`, `walkthrough`, `propose`, or `apply`. An explicit `init` creates the missing starter files. Keep the policy outside the public CW checkout and outside any verified candidate's source scope.

## Load preferences on entry to a phase

Within Workflow, use `comprehension-artifacts --project PROJECT --slice SLICE` before the subcommands below. For an ordinary walkthrough, use the standalone `walkthrough` command described above.

| Phase | Command | Files read when present, in order |
| --- | --- | --- |
| Design or revision | `personal-policy design` | `policies/design.md`, `policies/design/*.md` |
| Implementation or repair (general) | `personal-policy implementation` | `policies/implementation.md`, `policies/implementation/*.md` |
| Implementation or repair (Ruby) | `personal-policy implementation ruby` | `policies/implementation.md`, `policies/implementation/*.md`, `policies/ruby.md`, `policies/ruby[-_]*.md`, `policies/implementation/ruby/*.md` |
| Implementation across Ruby and JavaScript | `personal-policy implementation ruby javascript` | General implementation files, then Ruby files, then JavaScript files |
| On-demand Walkthrough | `personal-policy walkthrough` | `policies/walkthrough.md`, `policies/walkthrough/*.md` |

Use lowercase language names such as `ruby`, `javascript`, or `c-sharp`. Pass one name for each language the slice will change. Omit the names when only the general implementation policy applies. Both `policies/<phase>.md` and subdirectory `policies/<phase>/*.md` (plus `policies/<lang>[-_]*.md` and `policies/implementation/<lang>/*.md`) are auto-discovered in deterministic sorted order and deduplicated by resolved path; any unrecognized `.md` files are surfaced under `ignored_files` in `cw policy`. Phase-entry CLI outputs (`interact`, `create`, `approve`, `write`) also report `loaded_policies` when entering `design` or `implementation`. The CLI returns a JSON list of the selected files with their `path` and `content`. Apply the returned Markdown before drafting or changing code. Read each phase's current preferences on entry or resume. Requirements, Test Preparation, and Verification use their established instructions and the approved contract.

Walkthrough preferences can include language-specific notes scoped within `walkthrough.md`. Separate language filenames such as `ruby.md` remain implementation guidance. Read the Walkthrough preferences before explaining source.

When there is no applicable policy file, use the workflow defaults without prompting. If a configured package or selected file cannot be read, report the diagnostic and use the defaults. The selection commands only read files. Personal preferences are separate from persisted review records.

## Resolve conflicts

Apply instructions in this order.

1. Approved behavioral requirements and required workflow guarantees.
2. Human-approved design decisions and interfaces.
3. Applicable project engineering requirements and constraints.
4. Personal comprehension preferences.
5. Default stylistic guidance.

A personal preference can change presentation or choose among compatible implementation details. Preserve the higher-priority requirement if a preference materially conflicts. Tell the developer which preference conflicts, cite the approved contract or required check, and ask for a decision before applying any change to that contract. For example, if the Approved Design returns a status and fee in a result record, keep that interface even if the personal policy prefers a nullable fee. Use the existing Design Defect and review process if a significant approved decision needs to change.

## Grow a Personal Policy

Use this procedure when the developer asks `cw learn`, or when feedback after Design Approval, a verified refinement, or a walkthrough supports a reusable preference. Identify the developer's feedback and state what could apply to future work. If only one-off business corrections, project rules, or preferences already covered are present, explain that there is no useful update. If the package is unconfigured, offer `cw init` separately. A learning request authorizes preparing a proposal.

1. Choose the relevant phase or language from the feedback and read its existing policy. Design feedback goes to `policies/design.md`, general coding feedback to `policies/implementation.md`, language-specific coding feedback to a file such as `policies/ruby.md`, and explanation feedback to `policies/walkthrough.md`. Check for overlap, contradictions, and a rule that can express the preference with a small edit.
2. Choose one target file. Use Add for a new preference, Clarify for more precise wording, Replace when the developer changes a preference, Consolidate for overlapping rules, or Retire when the developer approves removing an obsolete rule. Keep unrelated Markdown intact and use a short reason or example when useful.
3. Run `personal-policy propose` with a JSON object containing `target` such as `policies/design.md`, `operation` (`add`, `clarify`, `replace`, `consolidate`, or `retire`), and `content` containing the full proposed Markdown. Use standalone `propose` and `apply` without a selected slice. The CLI returns the exact before and after text, resolved path, and `approval_sha256`. Show the developer the source feedback, target, reason, and proposed diff. Keep proposals in the conversation or a private temporary location.
4. Offer **Accept**, **Edit / Clarify**, or **Decline**. After an edit, present a fresh proposal for acceptance. After explicit acceptance of the shown edit, run `personal-policy apply APPROVED_SHA256` passing the **complete JSON returned by `personal-policy propose`** (which includes `before`, `path`, `approval_sha256`, etc. — **not** the original request JSON sent to `propose`). The digest binds the text to the resolved path. The command verifies what it was given, so the agent must obtain the developer's actual decision. Silence, Design Approval, accepting a source refinement, and passing tests supply no policy edit authorization. Decline leaves the file as it was. Any decision can be handled independently of Design Approval or Finish.
5. Check the returned status. If the file or configured path changed, preserve the current contents and offer a reconciled proposal for fresh acceptance. If a write fails, report the error and retain the proposed change for the developer. Use only the approved target and leave personal files uncommitted.

Prefer a policy location outside the target checkout. A project-local file is supported when it is outside candidate scope. A path overlapping checked source is rejected to preserve Source Identity.
