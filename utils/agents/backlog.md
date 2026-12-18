# Agent workflow backlog

Keep this list in dotfiles so the next session can see what's installed, what's
still a draft, and which changes need a decision.  Check items off after
verifying them.  A draft under `drafts/` stays out of deployment.

## High priority

- [x] Review [Git authentication](skills/git-host-auth/SKILL.md) with the user.  Preserve path-based Git and SSH for GitHub and GitLab.  Keep GitLab on the personal `glab` login.  Use direnv only for GitHub CLI.  Never hardcode identities or paths.
- [x] Require [scoped GitHub CLI operations](skills/git-host-auth/scripts/scoped_gh.py) for reads and writes.  Test inherited credentials, missing or conflicting tokens, wrong logins, linked worktrees, and global-login isolation with disposable fixtures.
- [ ] Revisit native T3 host operations only when they can demonstrably honor the same identity boundaries for reads, writes, watches, and linked worktrees.  Check with the user before changing these rules.

## Installed

- [x] Complete the initial inventory of shared and machine-local skills.  Keep client and host integrations local.
- [x] Replace `unslop` and `i-have-adhd` with [communication-style](skills/communication-style/SKILL.md).  Use formal casing for documents and PR descriptions, and the user's informal voice in chat and review comments.
- [x] Install [council](skills/council/SKILL.md) for independent code and plan reviews.  Shared defaults are GPT-6.3 Astra and Gemini 4 Neon, plus the latest stable Opus when a Claude subscription is available.
- [x] Consolidate audit, setup, inventory, and machine preferences in [manage-skills](skills/manage-skills/SKILL.md).  Keep `audit skills` and `show skills` read-only.  Repair only managed links on setup and verify a second run makes no changes.
- [x] Use `configure council` for the machine's roster and `configure accelerate` for each mode's provider, model, reasoning, fast mode, and worker cap.  Keep existing council files and one-off overrides intact.
- [x] Consolidate `swarm` and `zerg` into [accelerate](skills/accelerate/SKILL.md).  Keep the natural commands, allow mid-task switches and phase-specific requests, and preserve the user's stopping point and council choices.
- [x] Install standalone, read-only [catch-up](skills/catch-up/SKILL.md).  Summarize the goal, decisions, verified progress, blockers, and one next action.  Support conversation-only briefings when local or live data is unavailable.
- [x] Install [engineering-standards](skills/engineering-standards/SKILL.md).  Move shared verification rules out of `finish-story` and use them in story and feedback workflows.
- [x] Keep everyday guidance in the individual skills.  Remove the duplicated startup rules and limit setup to skill links.
- [x] Keep [git-host-auth](skills/git-host-auth/SKILL.md) and [no-coauthor](skills/no-coauthor/SKILL.md) separate.  The first handles account isolation and the second handles attribution.
- [x] Document every shared skill in the [guide](README.md).  Run `sh scripts/doctor.sh --skills` on macOS and Omarchy Linux or `.\windows\doctor.ps1 -Skills` on Windows 11.  Confirm runtime discovery separately.

## Story workflow

- [x] Install [story](skills/story/SKILL.md) and retire `start-story` and `finish-story`.  Preserve ticket prefixes, worktree placement and reuse, CodeGraph initialization, setup only, and scoped local commits.
- [x] Consolidate drafting, publishing, and follow-up in [pull-requests](skills/pull-requests/SKILL.md).  Keep separate references for [publication](skills/pull-requests/references/publication.md) and [review and CI](skills/pull-requests/references/follow-up.md).  Story retains merge authority.
- [x] Start both PR/MR fields with the ticket name when available.  Keep the purpose brief, point to concrete local results, and include visual evidence when useful.
- [x] Keep `check PR` and `watch PR` read-only.  Use `fix PR` for one pass over current feedback and CI failures, including verified pushes and replies.
- [x] Use `finish PR` for [full stop on an existing PR](skills/story/SKILL.md#get-an-existing-pr-ready).  Follow new feedback, CI, and approvals until the user can merge or queue.  Use `full send PR` to include the final merge.

| Request | Where the agent stops |
| --- | --- |
| `plan story` | Read the issue and code, recommend a plan, and ask only material questions.  Make no changes. |
| `start story` | Implement, verify, publish a draft, run one independent review, and fix valid findings.  Open the draft for the user even if CI is pending.  Keep it in draft without requesting reviews. |
| `full stop` | Repeat council review, fixes, and checks.  Open the ready PR for the user to merge or queue.  Leave auto-merge off and the PR outside the queue. |
| `full send` | Follow the same readiness checks, merge only the reviewed PR under repository policy, confirm the merge, and open the merged PR. |

Reuse the revised plan, checkout, and PR when switching levels.  Preserve
model and effort choices by phase.  Honor a pause or reduced authority
before the next write.  A ticket mention or a positive reaction to a plan
doesn't grant permission to start or merge.

## Workflow verification

- [x] Verify native macOS and Windows skill setup and audit in [CI on PR #25](https://github.com/chadhs/dotfiles/actions/runs/50224980171), including Windows junctions, repeat setup, and the PowerShell read-only check.

- [x] Complete the writing compatibility review using `chadstovern.com` at `9be601d`.  A new post and light edits preserved the blog's voice, humor, and Org syntax.  After [giving repository writing guidance priority](skills/communication-style/SKILL.md#repository-writing-guidance), a fresh session kept single spaces in the Markup Preview draft and two spaces in the explanation to the user.
- [x] Verify [worktree placement](skills/story/SKILL.md#prepare-the-checkout).  A disposable Git test placed a new story and a stack started from its linked checkout under `<primary-parent>/worktrees/<label>/<repo>`.  The stack retained its unpublished base commit.  T3 0.1.16 uses `~/.t3/worktrees/<project>/<branch-slug>-<hash>` on this machine, including an existing stacked pair.  Use `existing_worktree` to attach a prepared story checkout when launching a requested thread.
- [x] Check subscription detection and dry-run optional Opus, explicit rosters, unavailable effort, and review failures.
- [x] Verify independent machine settings, read-only defaults, invalid configuration handling, and preservation of an existing roster on a failed save.
- [x] Run an independent live council review of the same four-file snapshot.  Astra, Neon, and Opus matched the fingerprint.  Apply findings on queue-only checks, conflict resolution, and when to publish review replies.  This tested the council process, without merging a live PR.
- [x] Simulate the four levels, plan changes, setup only, conflicting instructions, changed heads, missing approvals, and a downgrade to manual merge.  Test repeat deployment, local overrides, references, and discovery in a fresh Codex session.
- [x] Dry-run both readiness phrases, read-only monitoring, one feedback pass, and CI-only fixes.  Test migration of old links while preserving local and third-party overrides.
- [x] Verify that fresh Codex sessions discover `accelerate` and `pull-requests` after migration.  Preserve local overrides and third-party links.  Document how to select swarm mode alongside Antigravity's built-in skill.
- [x] Confirm fresh Codex and T3 Antigravity sessions discover all ten shared and two local skills without the startup rules.  Verify repeated setup leaves agent instructions and machine settings untouched.

## Engineering decisions

The [engineering standards](skills/engineering-standards/SKILL.md) apply to
everyday work, stories, and review fixes.

- Write tests alongside implementation.  For bug fixes, show a regression test failing for the reported reason before changing the implementation, then show it passing.
- Prefer functional approaches where they fit the project.
- Include small, related fixes when they're safe to verify.  Keep broader cleanup separate.
- Ask about new dependencies during planning.  Add required ones during implementation.  At either full level, decide independently and explain the choice at handoff.
