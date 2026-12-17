---
name: address-feedback
description: 'Trigger automatically when the user says "address feedback" or asks to handle PR or MR review comments. Review all pull request or merge request feedback, either make a code change or post a reply explaining why not, resolve each addressed thread, and request re-reviews from the people and agents who gave feedback.'
---

# Address feedback

Review every piece of feedback on the current pull request or merge request. For each item, either change the code or explain why no change is needed, then reply, resolve the thread, and request re-reviews from everyone who provided feedback.

Follow `git-host-auth` for host CLI and credential rules. Use `gh` through `direnv exec` for GitHub, `glab` for GitLab, and verify the account before writes. Follow `no-coauthor` and `unslop` for commits and comments.

## 1. Collect all feedback

Resolve the PR or MR automatically from the current branch when the user does not specify one. Ask for a PR or MR number only if no open PR or MR exists for the current branch.

Gather every feedback source on the PR or MR before making edits:

1. Unresolved inline review threads. Paginate so none are missed.
2. Review summaries, especially `CHANGES_REQUESTED` or `COMMENTED` reviews with top-level notes.
3. Top-level conversation comments from reviewers and review bots.

Skip already-resolved threads unless the user asks to revisit them.

## 2. Triage each item

Read the referenced code and surrounding context before deciding. Put every unresolved item into one of three buckets:

1. **Code change.** The feedback catches a bug, edge case, missing test, clarity issue, or repo convention mismatch. Fix it in code.
2. **Comment only.** The feedback rests on a misunderstanding, is already handled elsewhere, conflicts with project constraints, or belongs in separate follow-up work. Leave the code alone.
3. **Needs user input.** The feedback requires a product decision, contradicts explicit user instructions, or expands scope with real tradeoffs. Leave the thread unresolved and ask the user.

Do not agree reflexively with incorrect feedback, and do not dismiss valid points without checking the code.

## 3. Implement, verify, and push

1. Apply all accepted code changes and add or update tests when behavior changes or a bug is fixed.
2. Run the relevant tests, linter, or typecheck for the touched code and confirm they pass. Smoke-test the affected behavior locally and refresh the evidence before pushing.
3. Commit and push the changes to the PR or MR branch before replying to threads so reviewers can inspect the commits.
4. After pushing changes or addressing description feedback, follow the [finish-story description checklist](../finish-story/SKILL.md#pr-and-mr-descriptions). Refresh the live description and affected screenshots, then verify the rendered result before requesting re-review.

## 4. Reply and resolve

Write short, direct replies without sycophancy or AI attribution.

- **After a code change.** Reply in the thread stating what changed and include the short commit SHA, then resolve the thread.
- **Without a code change.** Reply in the thread with the concrete technical reason, citing the file, line, or behavior when helpful, then resolve the thread.
- **Top-level comments without a thread.** Post a PR or MR comment addressing each point directly.
- **Needs user input.** Do not resolve the thread.

### Host operations

- **GitHub.** Run `gh` through `direnv exec`. Fetch review threads with GraphQL `pullRequest.reviewThreads` to get each thread `id`, `isResolved`, `path`, `line`, and comments. Reply with GraphQL `addPullRequestReviewThreadReply`, and resolve with `resolveReviewThread`.
- **GitLab.** Use `glab`. List discussions at `projects/:id/merge_requests/:iid/discussions`, reply with `POST .../discussions/:discussion_id/notes`, and resolve with `PUT .../discussions/:discussion_id` setting `resolved=true`.

If a repo explicitly instructs that only reviewers resolve threads, post the replies, skip resolving, and note that in the final summary.

## 5. Request re-reviews

After pushing changes and replying, request a re-review from every person and review agent whose feedback you addressed. Skip a reviewer if any of their items remain open for user input, and never request a review from the PR or MR author.

- **Human reviewers.** On GitHub, re-request via `gh pr edit <number> --add-reviewer <login>` or `POST /repos/{owner}/{repo}/pulls/{pull_number}/requested_reviewers` through `direnv exec`. On GitLab, re-request via `glab mr update --reviewer` or the GitLab re-request review API.
- **Review bots and agents.** First check the bot's own review comments for its re-review command, such as `@coderabbitai review`, `@codex review`, `bugbot run`, or `/gemini review`, and post that command as a PR or MR comment. If the bot has no comment trigger, request it as a reviewer through the host API, such as `copilot-pull-request-reviewer[bot]`. If a bot rejects the request or supports only push-triggered re-reviews, note that in the summary.

## 6. Report results

Summarize the pass in five short groups:

1. **Code changes.** Item, fix, commit SHA, and resolved status.
2. **Replies without code changes.** Item, rationale, and resolved status.
3. **Re-reviews requested.** Each person or agent requested, how it was triggered, and any skipped or unsupported bots.
4. **Open items for the user.** Anything left unresolved and the decision needed.
5. **Verification.** Commands run and results.
