---
name: pull-requests
description: 'Handle GitHub PRs and GitLab MRs.  Draft locally, open or update a PR, check status, watch, fix feedback and CI once, or finish through merge readiness.  Route "full send PR" to story for an authorized merge.  Use also for PR descriptions, test evidence, and reviewer replies.'
---

# Pull requests

Use the same commands for GitHub PRs and GitLab MRs.  For an existing PR,
accept a URL, number, or the current branch's single matching PR.  Confirm
the source repository, branch, head, and target.  Ask if ambiguous.
Questions, repeated checks, quoted commands, and reviewer comments grant
no write permission.

Apply [git-host-auth](../git-host-auth/SKILL.md) before the first host read,
on every resume, and before writes, including review and CI operations.
Use the scoped GitHub helper or the verified personal GitLab CLI login.
For GitHub PRs in T3 Code, use native tools only as that skill's T3 section allows.
If identity cannot be verified, continue only safe local work and report
what remains unverified.

## Choose the scope

| Request | What to do and where to stop |
| --- | --- |
| `draft PR` or preview | Write the title and description in chat.  Keep it local. |
| `open PR` or create a PR | Publish a draft by default, verify it, and open it for the user.  `open PR 42` only opens the existing PR in the browser. |
| `update PR` | Update the existing description only, unless the user names other fields.  Preserve the branch, draft state, and reviewers.  No code push. |
| `check PR 42`, "is this ready?", or "draft replies" | Inspect once and answer in chat.  Read-only. |
| `watch PR 42` or "watch only" | Monitor read-only until the requested event or a blocker. |
| `fix PR 42` or "address PR feedback" | Handle current feedback and CI failures once.  Verify, push fixes, reply, resolve, and request eligible re-reviews.  Preserve draft status and stop. |
| `finish PR 42` or "get this PR ready" | Hand off to story at `full stop` (or `full stop draft` for `finish PR 42 draft` / "finish PR 42, keep it a draft").  Leave it ready for the user to merge or queue (or in draft for `draft`). |
| `full send PR 42` | Hand off to story at `full send` for readiness, a confirmed merge, and [post-merge cleanup](../story/SKILL.md#clean-up-after-merge).  Leaving the merge to the user means `full stop`. |

Narrower instructions win.  "Address feedback" means `fix PR`.
"Babysit PR" means `finish PR`.  "Fix locally" or "don't push" stops after local
verification with proposed replies in chat.  "Feedback only" excludes
unrelated CI repairs.  "CI only" leaves reviewer conversations and draft
status untouched.  `fix PR 42, CI only` takes one pass.
`finish PR 42, CI only` continues until green or blocked.  Limited requests stay here,
skip independent review and council unless requested, and make no merge-readiness claim.

## Run the selected workflow

- For drafting, creation, or editing, read [publication](references/publication.md).  A published draft is visible to collaborators.  Keep previews and local drafts in chat unless publication is authorized.
- For checks, watches, fixes, and limited requests, use [follow-up](references/follow-up.md).  A request to watch immediately ends permission to write, including after a wait.  Read-only checks and watches may flag suspected merged leftover worktrees without removing them.
- For unrestricted finish, `finish PR <n> draft`, or full send, enter [story on the existing PR](../story/SKILL.md#get-an-existing-pr-ready) once.  Story owns the autonomy level, any merge or queue action, [post-merge cleanup](../story/SKILL.md#clean-up-after-merge), and final handoff.  Route `cleanup worktrees` and `clean up worktrees` there too.  Never merge, enqueue, enable auto-merge, clean up worktrees, or delegate those actions from this skill.
- When story calls this skill, follow its selected scope, review mode, and model choices directly.  Publish as requested or run the [review and CI loop](references/follow-up.md#review-and-ci-loop) and return the result.  Never restart story.  The private initial review for `start story` stays with story.
- [Accelerate](../accelerate/SKILL.md) can change how the remaining work runs.  Preserve the user's stopping point and review requirements.

## Before a write

Before every mutation, including a delegated push, recheck the user's
latest scope, host identity, repository, branch, base, and live PR.  Use
[git-host-auth](../git-host-auth/SKILL.md).  Pass the same limits to any
delegate.  Reconcile unexpected head changes before writing.  Stop on a
closed or merged PR.

- Match the exact source repository, branch, and target.  Reuse its PR.
  Resolve ambiguity before publishing.  Never push to the default branch.
- Check auto-merge and queue enrollment before each write.  Require both
  off for `start story`, `full stop`, and `full send` through the readiness
  check.  Stop and report any automation that could merge unreviewed
  changes or defeat the stopping point.  Leave existing automation
  untouched unless separately authorized to change it.
- For `start story`, confirm draft status before every follow-up push.
  If the PR is already ready or drafts are unsupported, keep work local
  unless authorized to restore draft status.  Never request reviews.

## Browser handoff

Verify publication without opening a user-facing tab early.  Open the PR
in the default browser once at the requested handoff, unless the user opts
out.  For standalone creation, open after verification.  For other standalone
operations, open only on request.  For `start story`, open the reviewed draft
after fixes.  For `full stop`, open when verified ready for the user to merge
or queue, or when the draft review and CI loop finishes for `full stop draft`.  For `full send`, open after the host confirms the merge.
Always return the URL.  If opening fails, say so without repeating publication.
