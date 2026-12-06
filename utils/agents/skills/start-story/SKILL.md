---
name: start-story
description: Formal git story workflow with a worktree, ticket-prefixed branch, and draft PR. Use when the user asks to start a story, start a ticket, or create a worktree; when a JIRA or Linear ticket id is given; or when the workspace is already under a worktrees/ directory. Do not use for casual commits, personal work, or a normal checkout of main or master.
---

# Start story

Formal consulting workflow. If this skill does not apply, stay on the current branch (including main). No worktree. No ticket prompt.

When creating a PR or MR, follow the git-host-auth skill.

At story kickoff, read the personal [finish-story skill](../finish-story/SKILL.md) and use it to plan acceptance evidence. Carry it forward when implementation starts or resumes and execute its checks before declaring the story done, without a separate invocation. For a setup-only request, stop after setup.

When resuming the same story in its existing worktree, continue there with finish-story. Create another worktree only when the task calls for one.

## Label

1. Ticket or label is the branch-name prefix and the PR/MR title prefix.
2. If cwd is `.../worktrees/<label>/<repo>`, use `<label>` from the path. Do not ask for a new ticket.
3. If the user invoked this skill and there is still no label, ask once. Never ask just because git is involved.

## Worktree

Use the primary checkout as the anchor, even when starting a stacked branch
from another worktree. The first worktree in `git worktree list --porcelain`
identifies that checkout. Create a sibling `worktrees/` directory under its
parent and put each checkout at `<parent>/worktrees/<label>/<repo>`. For
multiple branches on one ticket, give each its own descriptive label directory.
Keep the requested base commit independent of the destination path.

For example, a checkout at `~/src/team/beep/beep` gets a feature worktree at
`~/src/team/beep/worktrees/BEEP-384-reporting/beep`. When launching a T3
implementation thread, bind this prepared checkout with
`workspaceStrategy.type: "existing_worktree"` and its absolute path. T3's
managed root is one machine-wide location and cannot express this per-repo rule.

After creating the worktree, if `codegraph` is installed and the worktree has no
`.codegraph/` directory, run `codegraph init --yes` there before any code work.

## Commits and PRs

1. When implementing a story, stage and commit its changes on the story branch without a separate prompt. Keep unrelated edits out of the commit.
2. When the task calls for a PR/MR, push the branch and open the PR/MR without asking again. Default to a draft. Follow the repository's publishing and merge rules.
3. Write the PR/MR body with the unslop skill, then create it with git-host-auth (correct CLI and direnv).
4. git-host-auth opens the PR/MR in the default browser after create.
