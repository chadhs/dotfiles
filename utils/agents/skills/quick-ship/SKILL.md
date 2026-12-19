---
name: quick-ship
description: 'Ship a small, verified change directly without a PR/MR.  Use when the user explicitly says "quick ship" (commit and push), "cpr" (commit, push, resolve), or asks to commit, push, and resolve the thread on a straightforward change.'
---

# Quick ship

Use this skill for small, low-risk changes in personal or lightweight repositories (such as dotfiles) where the user explicitly asks to ship directly to the current branch without opening a PR/MR.

## Choose the action

| Request | What it does |
| --- | --- |
| `quick ship` ("commit and push") | Verify the change, commit only the intended diff, and push the current branch.  Leave the thread open. |
| `cpr` ("commit, push, resolve") | Verify the change, commit only the intended diff, push the current branch, and resolve the current thread when the runtime supports it. |

- Require an explicit user request to run `quick ship` or `cpr`.  Questions, quoted examples, or ordinary implementation requests grant no permission to commit, push, or resolve.
- Conditional requests such as `"if this is super easy and confirmed to work just cpr"` authorize shipping only when the change stays small, clear, and verified.  If any condition fails, keep the change local and hand back.

## When to stop locally

Stop without committing, pushing, or resolving if any of these apply:

- Verification fails, is inconclusive, or cannot confirm the change works.
- The change grows beyond a small, straightforward edit or hits an ambiguity that needs a user decision.
- Unrelated local edits cannot be cleanly separated from the intended diff.
- The repository or branch requires a PR/MR, is in the middle of a `story` or PR workflow, or rejects direct pushes.  Route PR/MR work to [story](../story/SKILL.md) or [pull-requests](../pull-requests/SKILL.md).
- Account identity cannot be verified with [git-host-auth](../git-host-auth/SKILL.md).
- A push is rejected or would require rewriting history.  Never force-push or bypass hooks.

## Ship the change

1. **Implement and verify.**  Follow [engineering-standards](../engineering-standards/SKILL.md).  Review the full intended diff and confirm the change works before staging anything.
2. **Verify identity and target.**  Apply [git-host-auth](../git-host-auth/SKILL.md) for the checkout's Git and SSH settings.  Confirm the repository, current branch, and remote.
3. **Commit.**  Stage only the files for this change.  Write a concise commit message following [no-coauthor](../no-coauthor/SKILL.md).
4. **Push.**  Push the verified commit to the current branch's remote over the checkout's configured transport.  If the push fails, stop and report without resolving.
5. **Resolve (`cpr` only).**  After the push succeeds, settle or resolve the current thread using the runtime's thread tool (such as `t3_thread_organize` in T3 Code).  If the runtime has no thread-resolution tool, finish with the handoff note.

## Hand off

Keep the reply concise.  Report what changed, how it was verified, the commit SHA and pushed branch, and whether the thread was resolved.  If you stopped locally instead of shipping, explain why and leave the thread open.
