---
name: engineering-standards
description: Apply when implementing or revising code, tests, scripts, configuration, or documentation, with or without a ticket.  Use the dependency guidance when planning a change that needs a new package.  Planning, status, and review-only requests stay read-only.
---

# Engineering standards

Apply the same standard to local work, stories, and review fixes.  The user's
request sets where to stop.  These standards grant no permission to create
a worktree, commit, publish, merge, or deploy.

## Before changing anything

1. Read the relevant project instructions, nearby code, tests, and callers.  Check the current working state and preserve unrelated edits.
2. Identify the observable result, what must keep working, and how to prove both.  Use the ticket's acceptance criteria when available.  For a small request, do this silently.

## Dependencies

Check whether existing code or libraries meet the need.  Follow the project's
package manager, lockfile, and dependency policies.

- **Planning only.** If proposing a new dependency, explain why it helps, name the best alternative, and ask whether to include it.  Leave files unchanged.
- **Implementation, including `start story`.** Add a required dependency without a separate approval step.  Skip convenience additions.
- **`full stop` and `full send`.** Decide independently, including during internal planning.  Choose the best fit for the project, proceed, and briefly explain the decision at handoff.

Carry forward decisions the user already made when switching modes.

## Test timing

- **Features and refactors.** Write or update tests alongside implementation.  Cover observable behavior and meaningful failure paths.
- **Bug fixes.** Before changing the implementation, run the smallest regression test that exposes the bug.  Reuse an existing test or write one.  Show the failing command and the expected versus actual result before fixing the cause.  A setup failure doesn't count.  Rerun the same test after the fix and report the result.

If automation is impractical, explain why and use a repeatable manual
reproduction before and after the fix.  Label anything you couldn't reproduce.

## Make the change

- Prefer a functional approach when it makes the code clearer.  For example, keep calculations pure and handle I/O separately.  Follow local idioms and avoid rewriting working code just to change its style.
- Keep the main task in focus.  Fix small, low-risk issues you encounter in the same area when you can verify them with the change.  Mention those fixes briefly.  Leave unrelated cleanup and broader refactors for separate work.
- For public interfaces, stored data, and queued messages, identify which clients and existing records must keep working.  Preserve compatibility unless a breaking change is intentional.  Explain the transition and recovery plan when needed.
- Update affected callers, tests, and documentation together.  If a skipped check would have caught the bug, correct how it runs.

## Verify the final change

Follow the project's required checks.  Start with focused checks and
broaden them based on what could break.  Use all applicable rows.

| Change | What to verify |
| --- | --- |
| Documentation | Check changed references and try changed instructions where safe.  Proofread a wording-only edit in context. |
| Script or configuration | Validate syntax and exercise the affected command or setting in isolation.  For installers, check reruns and preservation of existing user state. |
| Application behavior | Run focused tests and exercise the real entry point locally.  Check the changed path and a nearby regression risk.  For APIs, jobs, or CLIs, inspect the response or resulting state. |
| UI | Exercise the running application with safe sample data.  Capture captioned screenshots of decisive states and a short recording when timing matters.  Keep evidence local unless sharing is authorized. |
| Shared interfaces or persistent data | Expand checks to affected consumers, compatibility, and failure recovery.  Test migrations on disposable data and explain rollback limits. |

Review the entire intended diff against the correct base, including pending
local changes and new files.  Trace affected paths against the goal.  Inspect
failures, fix those caused by the change, and rerun affected checks after
the final edit.  Before calling a failure unrelated, compare it with the
baseline under the same conditions and check that it hasn't worsened.
If you can't establish the cause, say so.  Never weaken a check to make it pass.

## Hand off

For a plan, describe proposed checks and expected results.  Stop there.

After implementation, lead with the result.  For substantive changes, connect each expected
behavior to actual evidence.  Identify the tested revision or local changes,
commands, and meaningful results.  Label anything failed, blocked, or untested.
Keep a trivial handoff to a sentence when that covers it.

For every implemented story and any user-visible behavior change, include
**Verify locally** in the reply.  Give short numbered steps from the actual checkout with the
prerequisites, copy-ready commands or actions, fresh sample inputs, and
expected results for the change and the nearby check.  Flag steps you
couldn't exercise and why.
