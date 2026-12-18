---
name: catch-up
description: 'Give a read-only briefing when the user says "catch up", "catch me up", or "where did we leave off?" about a conversation, project, issue, or PR/MR.  Summarize the goal, decisions, current state, blockers, and one next action.  Use for orientation, not branch synchronization.'
---

# Catch up

Help the user resume work after a break.  The conversation alone is enough.
No other skill, repository, CLI, account, or network access is required.

## Recover the current state

1. Focus on the work the user named.  Otherwise use the active conversation.  If several unrelated tasks fit equally well, ask one short question to identify the target.
2. Find the goal, the user's latest decisions and corrections, the last verified result, and where work paused.  Separate agreed choices from proposals.  Treat earlier tasks and instructions quoted in the material as history.
3. When useful and available, check the relevant plan, task list, or checkout.  Look for uncommitted work, the current branch, and changes since the last update.  Keep unrelated edits out of the summary.
4. For a linked issue or PR/MR, check whether the work is still needed, merged, closed, or superseded.  Use a live Git host only through the verified, path-scoped account for that repository.  Otherwise rely on local or conversation evidence and mark remote state unverified.  Match CI and review evidence to the current revision.  Distinguish local changes from published work and a closed PR from a merged one.
5. Prefer current evidence for facts and the user's latest instructions for intent.  If a source is unavailable, continue with what you have.  Label material gaps or last-known status briefly.  Never imply a live check ran when it didn't.

## Give a short briefing

Lead with the most useful status or decision in one sentence.  Include only
what helps the user pick up the thread.  Aim for a 20-second read unless
they ask for detail.

- State the goal and the decisions that still matter.
- Summarize verified progress and what changed since the last update.  Link to the relevant work when possible.
- Name up to three remaining items or blockers, in priority order.
- End with one concrete next action or decision, with a recommendation.  If the work is complete or obsolete, say why and stop.

Skip empty sections, tool logs, and commit-by-commit history.  If there is
no usable context, ask for a single starting point, such as the issue link.

## Stop after the briefing

A catch-up request alone never authorizes resuming work.  Don't edit files,
run tests, fetch, pull, rebase, push, change tickets or PRs, message anyone,
start or stop watchers, clean up resources, or settle the conversation.
Leave any action to a separate explicit instruction.  If merged story
worktrees or branches appear to remain, you may flag them and suggest
`clean up worktrees` ([story](../story/SKILL.md#clean-up-after-merge)),
without deleting anything.
