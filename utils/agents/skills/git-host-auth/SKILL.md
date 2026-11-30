---
name: git-host-auth
description: Use git for all Git operations, including commits and pushes. Use gh for GitHub actions, including opening and reviewing pull requests (PRs). Use glab for GitLab actions, including opening and reviewing merge requests (MRs). Covers SSH pushes and path-specific GitHub authentication with direnv.
---

# Git host auth

Use `git` for all Git operations. Use `git commit` with the repository's configured author and signing settings. When a branch needs pushing, use `git push` over SSH with the repository's configured key before opening the PR or MR.

## Host CLI

For host-specific actions, choose the CLI from `origin`. Never prompt about tickets, worktrees, or whether to use main.

1. Run `git remote get-url origin`.
2. GitLab host (gitlab.com or a `gitlab.` host) → `glab`.
3. GitHub host (github.com or a `github.` host) → `gh`.

## GitHub (`gh`)

Use `gh` for GitHub PR operations, including reading review threads and submitting reviews. Do not trust a global `gh auth` session. The token depends on the repo path.

1. Use the credential directory named by the user or project instructions. Otherwise start at the checkout root (`git rev-parse --show-toplevel`) and let direnv find the approved `.envrc` there or in a parent directory. If a linked worktree is outside that directory tree, use the original checkout as the direnv starting point.
2. Run every `gh` command through `direnv exec <credential-directory> gh ...`. The `.envrc` must export `GH_TOKEN` or `GITHUB_TOKEN` for `gh` to receive it.
3. Before a `gh` operation that writes to GitHub, run `direnv exec <credential-directory> gh api user --jq .login` and confirm the login matches the project's expected account.
4. From the target checkout, create GitHub PRs only with `direnv exec <credential-directory> gh pr create`.
5. If the account check fails, the command is unavailable, or PR creation fails, stop and report the specific blocker. Recommend a workaround that addresses the cause. When a manual command would help, give the user a copy-ready command with the actual checkout path and arguments. Keep any `gh` command under direnv and verify the expected account before suggesting a write.

## GitLab (`glab`)

Use `glab` for GitLab MR operations, including reading discussions, commenting, and approving MRs. Skip direnv unless the repo's `.envrc` exports GitLab credentials.

## After create

Open the new PR or MR in the default browser (`gh pr view --web` or `glab mr view --web`, still via direnv for `gh`).
