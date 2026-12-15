# Personal Comprehension Policy starter

Copy this directory to a location you own. These files illustrate preferences that can help an agent write designs and code you find easier to read. Edit the Markdown directly and keep the preferences that fit how you work. The workflow's defaults cover everything else.

Set `CW_PERSONAL_POLICY_DIR` in the agent's command runner to the directory you copied. For example, in a terminal that launches the agent:

```sh
export CW_PERSONAL_POLICY_DIR="/absolute/path/to/my-comprehension-policy"
```

| Optional file or directory | When the agent reads it |
| --- | --- |
| [policies/design.md](policies/design.md) or `policies/design/*.md` | Design and Design revisions |
| [policies/implementation.md](policies/implementation.md) or `policies/implementation/*.md` | Implementation and repairs |
| [policies/ruby.md](policies/ruby.md), `policies/ruby[-_]*.md`, or `policies/implementation/ruby/*.md` | Implementation or repair involving Ruby |
| [policies/walkthrough.md](policies/walkthrough.md) or `policies/walkthrough/*.md` | On-demand explanation of source, with or without a Workflow slice |

Add a file such as `policies/javascript.md`, `policies/javascript_style.md`, or `policies/implementation/javascript/rules.md` for another language. Use lowercase language names and hyphens where needed. Add a rule, reason, or example whenever it helps communicate your intent. Rename or delete any optional file to stop applying it. Keep the `policies/` directory while the package is configured. Run `cw policy` to verify which files are active and whether any unrecognized `.md` files appear in `ignored_files`.

Preferences operate within the Approved Design and project requirements. See the [Personal Comprehension Policy guide](../../skill/references/personal-comprehension-policy.md) for selection and conflict handling.

The agent can suggest an edit when developer feedback reveals a reusable preference. Review the proposed diff and accept it explicitly before the agent applies it. Keep your personal files outside the verified source scope.
