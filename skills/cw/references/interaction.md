# CW commands in agent chat

Use the subcommand after the Skill invocation or conversational `cw`. A host may pass the subcommand without the Skill name. When there is no subcommand or other request, use Status. For a plain-language request, route the developer's explicit intent to the corresponding capability. Pass any target, scope, or feedback as data.

## Read the route

Run the following using Ruby 3.3. Use the Artifact CLI at `runtime/bin/comprehension-artifacts` relative to the installed Skill, or `bin/comprehension-artifacts` in the development checkout. Pass the actual target directory. Omit `--slice SLICE` when no slice was selected. For `start`, use the newly requested slice ID if supplied.

```sh
ruby "/absolute/path/to/installed/cw/runtime/bin/comprehension-artifacts" \
  --project PROJECT --slice SLICE interact [COMMAND]
```

Run `interact` with no command or use `interact status` for the same checked status. Public commands are `status`, `design`, `implement`, `walkthrough`, `learn`, `policy`, and `version`. Pass optional arguments literally, as in `interact walkthrough 'TransactionProcessor#process'` or `interact policy implementation ruby`. If the route is `select`, show the slices with their checked phases and checkout paths, then rerun with the developer's chosen project and slice. Reuse a selection already made in this conversation. The controller can also find an unambiguous active slice in the target checkout and its registered worktrees.

## Show status

Use the returned `phases`, `current`, `mode`, `next`, `actions`, `references`, `source`, `verification`, and `blocker`. Show the entire workflow with completed, current, and upcoming phases. Use the user's working language. Link relevant artifact paths from `artifact_root` and source paths from the returned project or recorded Git revision. Call out a stale or archived report exactly as such. Show integrity errors and the legitimate recovery step, even when a phase is unknown. Mode describes the next checked operation. It does not prove an agent process is currently running.

Use this Mermaid structure where the host renders it. Apply progress markers only to the phase IDs returned by the controller. Use a legend for completed, current, upcoming, or unknown. Show the optional Walkthrough and Personal Policy Learning branches without progress markers. At Verified Review, present Walkthrough / Explain once with its `cw walkthrough` command hint. A blocked slice can have a marked phase when the saved block identifies one.

```mermaid
flowchart TD
    design["Design"] --> design_review{"Human Design Review"}
    design_review -->|Feedback| design
    design_review -->|Approve| requirement_extraction

    subgraph autonomous["Autonomous after Design Approval"]
        requirement_extraction["Requirements Extraction"] --> test_preparation["Test Preparation"]
        test_preparation --> implementation["Test-Driven Implementation"]
        implementation --> verification["Independent Verification"]
    end

    verification -->|Repair| implementation
    verification -->|Design Defect| design
    verification -->|Conformant| verified_review{"Verified Developer Review"}
    verified_review -.-> walkthrough["Walkthrough / Explain (optional)"]
    walkthrough -.->|Return to review| verified_review
    verified_review -->|Refine| implementation
    verified_review -->|Finish| complete(["Completed"])

    design_review -.-> learning["Personal Policy Learning (optional)"]
    verified_review -.-> learning
    walkthrough -.-> learning
```

For the text fallback, show the eight phases in order using ✓ completed, ● current, ○ upcoming, and ? unknown. Feedback returns to Design. At Verified Review show three choices. Optional Walkthrough / Explain can be repeated and returns to the same review. Refine returns through Implementation and Independent Verification. Finish can complete the slice directly. Present Personal Policy Learning as an optional side action. Show the mode, next step, available actions, and relevant links beneath either view.

Give concise command hints using the returned actions. For Not Started, show `cw design <goal>` alongside the workflow overview.

## Follow the route

| Route | Procedure |
| --- | --- |
| `start` | Confirm the goal and scope from the request, select a new readable ID, and use [source workspace preparation](implementation-workflow.md#source-workspace) before `create`. Then enter Design. |
| `resume` | Use the checked `controller` state and `next_guides` already returned by `interact resume` (do not run a separate `resume` CLI call unless rechecking after external edits). Follow [recovery](implementation-workflow.md#resume-after-an-interruption) and the [phase table](implementation-workflow.md#phases-and-exit-conditions). For a completed slice, show the result and available read-only actions. |
| `design` or `design_review` | Use the checked `controller` state and `next_guides` already returned by `interact design` (do not run a separate `resume` CLI call). Continue the current draft, revision, or pending Markdown review. At `record_defect`, follow the [Design Defect outcome](implementation-workflow.md#verification-outcomes) before drafting. Once the developer approves, proceed with the normal handoff. |
| `refine` | Recheck state and Source Identity, then follow [Refine verified code](implementation/refine.md). Obtain the requested improvement if missing. For a stale candidate, explain the drift and check the exact recorded baseline before starting. Return to Verified Review after fresh verification. Wait for a separate Finish decision. |
| `walkthrough` | Read the bundled [Walkthrough guide](walkthrough/walkthrough.md) and use it for the requested source target. Uses Two-Phase Capture (`walkthrough begin`/`capture`/`abort`) silently behind the scenes for runtime-grounded traces with deterministic Git rollback, falls back to explicit Static Fallback when unavailable, keeps persistent repo state read-only by default, replies directly in chat (~1–1.5 screens, debugger-style with **Step Into** follow-ups), and only exports to Markdown on explicit request. |
| `learn` | Follow [Personal Policy Growth](personal-comprehension-policy.md#grow-a-personal-policy) with the developer feedback identified by the request. If no reusable preference is supported, say so. When the package is unconfigured or its directory is missing, offer `cw policy init`. Report other read errors. |
| `policy` | Show the returned directory, discovery source, applicable files and read errors. Include rule contents for a focused request. Explain that the developer can edit the Markdown or use `cw learn` to propose an exact change. Use `cw policy init` to initialize starter files. |
| `init` | Show the target and starter files. An explicit request for `cw policy init` authorizes those files. Use the [setup command](personal-comprehension-policy.md#configure-the-directory) and report the files created and preserved. A suggestion to initialize does not authorize writes. |
| `version` | Show the returned CW package `version` from the bundled runtime. |
| `unavailable` | Explain the returned message and checked next step. A refinement needs an open Workflow slice and the relevant verification baseline. Use ordinary editing for other projects only if the developer asks for that work. |

At Verified Review use the [review choices](implementation-workflow.md#verified-implementation-review) (including the [Build Design snapshot](implementation/build-design.md) when a structural delta exists) for an explicit **Walkthrough / Explain**, **Refine**, or **Finish** response. Recheck the slice before acting on a later reply. Help, status, walkthroughs, policy inspection, and policy proposals leave the primary workflow state unchanged.
