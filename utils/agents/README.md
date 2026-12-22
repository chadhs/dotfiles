# Agent skills

Start with [machine setup](#machine-setup) on a new computer.  If your skills
are already installed, jump to the [developer workflow](#developer-workflow).

## Machine setup

Say `setup skills` to install or repair the shared skills on this machine.
If your agent can't find [`manage-skills`](skills/manage-skills/SKILL.md)
yet, run the [standalone installer](#install-or-repair-skills-only) from
your dotfiles checkout.  Open a fresh session and say `show skills` to
confirm what the agent can see.

| Request | What happens |
| --- | --- |
| [`setup skills`](#install-or-repair-skills-only) | Audits the machine, repairs managed skill links, prompts once for unconfigured `council` or `accelerate` preferences (defaulting to auto), and audits again.  Keeps valid settings, local overrides, and third-party files.  A clean rerun needs no changes or prompts. |
| `show skills` | Lists the skills, what they do, and the current council and acceleration preferences.  Read-only. |
| [`audit skills`](#audit-this-machine) | Reports missing skills, conflicts, invalid settings, and availability by agent.  Read-only. |
| [`configure council`](#choose-a-council-for-this-machine) | Selects reviewers and reasoning levels for this machine.  Use `show council` to inspect them. |
| [`configure accelerate`](#choose-acceleration-preferences) | Sets swarm and zerg preferences for this machine.  Use `show accelerate` to inspect them. |

### Install or repair skills only

After adding, renaming, or removing a skill, rerun `setup skills` or use
the [manager](skills/manage-skills/scripts/manage.py) directly.  On macOS
or Linux, including Omarchy, run this from the checkout root.

```sh
python3 -IB -X utf8 utils/agents/skills/manage-skills/scripts/manage.py setup
```

On Windows 11, run this in native PowerShell (replace `python` with `py -3`
if using the Windows Python launcher).

```powershell
python -IB -X utf8 .\utils\agents\skills\manage-skills\scripts\manage.py setup
```

Replace `setup` with `audit`, `show`, `show council`, or `show accelerate`
for read-only checks.  Add `--details` to the inventory for paths and
descriptions.  Use `configure council` or `configure accelerate` with JSON
on standard input to explicitly save preferences.

Setup uses the current checkout.  Pull updates separately.  It never
runs the full [dotfiles installer](../../deploy.sh), installs packages,
or changes Git or SSH settings.  It creates symlinks on macOS and Linux
and directory junctions on Windows.  Local skills take precedence in
`~/.agents/skills`.  Setup removes stale managed links, except while a
skill source is held for repair, and leaves real directories, foreign
links, and custom search paths intact.  A nonzero exit means a conflict
or other finding remains.  Inspect the final report before taking
further action.

## Developer workflow

Ask in plain language or name a skill directly.  For a typical change,
[catch up](#catch-up-on-current-work), [plan the story](#choose-where-a-story-stops),
[implement and test](#everyday-skills), [review the diff](#review-a-plan-or-diff),
and [work on the PR](#work-on-a-pr).  Each step also works on its own.

### Catch up on current work

Say `catch me up on the export PR` or use [`catch-up`](skills/catch-up/SKILL.md)
directly with `$catch-up` in Codex.  You'll get the decisions, progress,
blockers, and one next step.  The agent works from the conversation and
checks live state when available.  This is read-only.

### Choose where a story stops

Use [`story`](skills/story/SKILL.md) with an issue ID, URL, or the story
already in the conversation.  In Codex you can also say
`$story full stop ABC-123`.  The same commands work for GitLab merge requests.

| Request | What the agent does | What you get |
| --- | --- | --- |
| `plan story ABC-123` | Reads the issue and code, recommends decisions, and asks about material choices.  Makes no changes. | A plan you can steer. |
| `start story ABC-123` | Implements, verifies, publishes a draft, gets one private independent review, and fixes valid findings. | The draft opens for you, even if CI is pending.  No reviewer requests. |
| `full stop ABC-123` | Works through independent review (single implementing-model reviewer by default, or council with `use council`), fixes, CI, and required approvals.  Marks the PR ready for review by default; use `full stop draft` to keep it a draft.  Never merges, enables auto-merge, or enters a merge queue. | The ready (or draft, for `full stop draft`) PR opens for you. |
| `full send ABC-123` | Follows the same review process, merges the reviewed revision under repository rules, and runs [post-merge cleanup](skills/story/SKILL.md#clean-up-after-merge) on its own eligible worktree and branches. | The merged PR opens after confirmation. |

For just a worktree, use `start story ABC-123, setup only`.  For changes to
an approved plan, keep talking in the same thread.  For example, `keep the
existing API and start story` uses that decision, and `take it to full stop`
continues on the draft.  `full send, but leave the merge to me` means
`full stop`.  Say `full stop draft` (or `finish PR 42 draft`) to run the
full stop loop while keeping the PR in draft.  A bare ticket mention or "looks good" doesn't raise autonomy.

After a manual merge, say `cleanup worktrees` or `clean up worktrees`
(optionally naming one PR) to reconcile eligible merged story worktrees in
the current repository under [story's post-merge cleanup rules](skills/story/SKILL.md#clean-up-after-merge).
This includes clean T3 worktrees once their owning thread or delegate has
completed and settled, and no other session or pending task uses them.
Plans, drafts, `full stop`, `finish PR`, setup only, and read-only checks
leave worktrees and branches intact.

Choose models and effort by phase, for example `plan story ABC-123 with
Astra high`, then `start story using Neon high for review`.  Preferences
carry forward for that story until changed.  Default review uses one fresh
read-only subagent on the implementing model (or the active model on an
existing PR).  Add `use council` to run a multi-vendor council instead; a
story-wide effort includes council, while a story-wide model leaves the
council roster intact.

### Everyday skills

Agents can discover these skills from their descriptions.  Name a skill
directly when you want to make its use explicit.  `setup skills` leaves
your personal and project instructions alone.

| Skill | Example request | What it covers |
| --- | --- | --- |
| [`engineering-standards`](skills/engineering-standards/SKILL.md) | `fix the export bug and show me how to verify it` | Demonstrates a failing case before bug fixes, writes tests alongside features, and scales verification to risk.  Covers dependencies, functional code where practical, and small related fixes, with or without a ticket. |
| [`git-host-auth`](skills/git-host-auth/SKILL.md) | `check which account would open this PR` | Uses path-based Git and SSH for both hosts, direnv for GitHub CLI, and the stored personal login for GitLab CLI.  Stops on an unverified account. |
| [`no-coauthor`](skills/no-coauthor/SKILL.md) | `draft a commit message for this diff` | Omits AI bylines, generated footers, and session links from commits, PRs, MRs, and comments.  Preserves credit for named human collaborators. |
| [`quick-ship`](skills/quick-ship/SKILL.md) | `if this is super easy and confirmed to work just cpr` | Ships small, verified changes directly without a PR/MR.  `quick ship` commits and pushes the current branch; `cpr` also resolves the thread.  Stops locally if verification fails or the change isn't straightforward. |
| [`communication-style`](skills/communication-style/SKILL.md) | `draft a review comment in my voice` | Uses conventional casing for issues, documents, and PR descriptions.  Chat and comments are mostly lowercase.  Repository writing guidance takes priority for the content it covers.  Direct replies keep your usual style.  Drafts stay local unless you ask to send them. |

#### Check the Git account

Each checkout's existing Git and SSH settings apply to both hosts, including
linked worktrees.  For GitHub, the [helper](skills/git-host-auth/scripts/scoped_gh.py)
loads the approved direnv scope in a clean child process, matches the CLI
login against the configured SSH key's account, and binds the command to
the remote.  For GitLab, `glab` keeps using its stored personal login.
In T3 Code, agents may read PR status, checks, and CI logs, and link or watch
PRs natively.  They may also create PRs there after checking the account.
Other agent writes go through the helper.  You can use every PR control in
the app.  See [Git and GitHub accounts](../git-accounts/README.md)
for the setup checklists.  If another tool requires incompatible authentication,
stop the affected operation.  Check Antigravity's built-in `permissioned-github`
restrictions before a push.  Never switch from SSH to HTTPS to get around
a transport restriction.

To check a GitHub checkout without reading or writing repository data,
run the following from that checkout.  It contacts GitHub over SSH and
checks the authenticated user.  See [GitHub usage](skills/git-host-auth/SKILL.md#github)
for remote, credential directory, and PR options.

```sh
python3 -IB "$HOME/.agents/skills/git-host-auth/scripts/scoped_gh.py" -- check
```

#### Write in your voice

`communication-style` combines the former `unslop` and `i-have-adhd` skills.
Say `normal mode` or `stop adhd mode` to suspend the extra reply structure
for the session.  Plain writing preferences still apply.  The reply guidance
adapts [ayghri/i-have-adhd](https://github.com/ayghri/i-have-adhd/tree/24d22f783e57cb73c957848b588c6f651b6f9cd8/skills/i-have-adhd)
at commit `24d22f783e57cb73c957848b588c6f651b6f9cd8` and retains its
[MIT license](skills/communication-style/LICENSE).

### Review a plan or diff

Use [`council`](skills/council/SKILL.md) when you want independent reviews
from the models [selected for this machine](#choose-a-council-for-this-machine).

| Request | What happens |
| --- | --- |
| `council plan` | Review the proposed approach, tradeoffs, and verification plan. |
| `council review this diff` | Review the current change and report findings in chat. |
| `council fix` | Fix verified issues locally and run a fresh review if anything changed. |

Standalone council requests never publish changes.  In `full stop`, `full send`,
`finish PR`, and `full send PR`, review defaults to one fresh subagent on the
implementing or active model; pass `use council` (or `with council`) to
activate multi-vendor council review for that story or PR.

### Work on a PR

Use [`pull-requests`](skills/pull-requests/SKILL.md) for GitHub PRs and
GitLab MRs.  For an existing PR, give a number, a URL, or the current
branch's PR.  In Codex, try `$pull-requests check PR 42`.

| Request | What it authorizes | When it stops |
| --- | --- | --- |
| `draft PR` | Prepare a title and description in chat. | No push or publication. |
| `open PR` | Publish a draft by default and verify it. | Open the PR for you.  `open PR 42` only opens the existing PR. |
| `update PR 42` | Edit the existing description unless you specify other fields. | Verify the update without pushing code or changing draft status. |
| `check PR 42` or `is PR 42 ready?` | Read-only status and blockers. | One update. |
| `watch PR 42` | Read-only monitoring, even if CI fails. | The requested event or the first actionable update. |
| `fix PR 42` | Fix current CI failures and review findings, verify, push, reply, resolve threads, and request eligible re-reviews. | One pass.  Preserve draft status and report new or pending work. |
| `finish PR 42` | Run `full stop` on the existing PR (marks ready for review by default; add `draft` to keep it a draft).  Fix conflicts, CI failures, and review findings.  Repeat independent review (or council with `use council`), follow new feedback, and wait for approvals. | Open the PR for you to merge or queue, or report a genuine blocker. |
| `full send PR 42` | Run the same readiness checks, merge under repository rules, and clean up its eligible story worktree and branches. | Open the confirmed merged PR or report a blocker. |

`address feedback` and `address PR feedback` still mean `fix PR`.
`get this PR ready` and `babysit PR` mean `finish PR`.  Use `fix PR 42 locally` to stop
before pushing or posting.  For CI alone, `fix PR 42, CI only` takes one
pass and `finish PR 42, CI only` continues until green or blocked.

**Ready for review** means the PR is out of draft.  **Ready to merge**
requires current independent review evidence (or council evidence when requested),
passing required checks, resolved blockers, and required approvals.  **Ready to queue** means only queue-specific checks
remain.  Neither `fix PR` nor `finish PR` merges, enables auto-merge, or
enters the queue.

PR and MR titles and descriptions both start with the ticket name when
available.  If only the key is known, use that.  Without a ticket, lead
with the change.  Keep the purpose and local verification easy to scan.
Include screenshots or a short recording when they help reviewers judge
the result.

### Choose how a task runs

Use [`accelerate`](skills/accelerate/SKILL.md) with any task, including
another skill.  Say the mode before the task or switch mid-task.  In Codex,
you can also use `$accelerate swarm` or `$accelerate zerg`.

| Mode | Example request | How the agent works |
| --- | --- | --- |
| `swarm` | `swarm plan story ABC-123` | Spares no expense to get it right and fast.  When a model or reasoning level isn't already chosen or saved, asks once when you request swarm, recommending the thread's current ones and offering a stronger option.  Then it spreads work across as many parallel workers as help, explores alternatives, and checks conclusions independently. |
| `zerg` | `zerg fix PR 42 locally` | Optimizes purely for speed.  Spreads work across as many small parallel assignments as help and uses fast models with fast mode or priority service when available. |

Say `swarm it` or `zerg it` to switch for the rest of the current task
without repeating your request or restarting completed work.  For example,
start with `zerg full stop ABC-123`, then say `swarm the review`.  The agent
returns to zerg after the review and still leaves the merge to you.

Explicit limits like `use only Neon` or `at most three workers`
take precedence.  Both preserve the active review mode, council selection,
each council reviewer's model and effort, account checks, and stopping point.
Acceleration alone never activates council.
A plan stays read-only and a local fix stays local.

Antigravity has a built-in `swarm`.  Say `accelerate using swarm` to select
the dotfiles version explicitly.

## Reference

### Audit this machine

Say `audit skills` or, in Codex, `$manage-skills audit` for a read-only
report.  The detailed report previews pending skill link changes.  After
changing skills, run the audit again in a fresh session.  The agent can compare
its own skill list with the files on disk and flag missing capabilities,
such as a runtime that can't delegate a council review.

Run the audit from the dotfiles checkout, even before the skill is installed.

| Platform | Summary | Include paths and descriptions |
| --- | --- | --- |
| macOS or Linux, including Omarchy | `sh scripts/doctor.sh --skills` | `sh scripts/doctor.sh --skills --details` |
| [Windows 11](../../windows/README.md#agent-skill-audit) in PowerShell 7 | `.\windows\doctor.ps1 -Skills` | `.\windows\doctor.ps1 -Skills -Details` |

Both entry points run the same Python 3 inventory and group agents with
identical results into numbered columns.  PyYAML is optional.  macOS and
Linux also check the three skill directories managed by `deploy.sh`.
Windows checks the shared directory under `%USERPROFILE%\.agents\skills`,
detected agents, and configured T3 providers.  It follows directory
junctions and symlinks.  Run it in native Windows to check that profile.

| Result | Meaning |
| --- | --- |
| `path` | A definition exists in a known search path.  Runtime loading and required tools still need confirmation. |
| `missing`, `invalid`, or `conflict` | A managed skill is missing, a definition needs attention, or competing files share a name.  Check the reported paths and local overrides first. |
| `off` or `?` | T3 explicitly disabled the provider, or its search paths couldn't be determined. |
| `-` | A skill outside the shared and local sets wasn't found for this agent.  Tool-specific bundles are listed separately. |

The command checks user-level directories and local T3 provider settings.
Project overrides, remote profiles, and runtime-only plugins can change
what a particular session sees.  The audit skips hidden backups and plugin
caches.  It returns a nonzero status for detected problems and makes no
repairs.  Run it locally before sharing the detailed output, which can
contain private skill names, descriptions, and paths.

### Choose a council for this machine

`setup skills` prompts once per unconfigured machine for council and
acceleration preferences, defaulting to **auto**.  `audit skills` stays
read-only and flags unconfigured preference files without changing anything.
You can also run `configure council` anytime to switch between auto mode and
a pinned roster, or `show council` to check the result.  Deployment never
changes machine preferences.

1. A roster named in a request or story applies just to that work.
2. Otherwise, `~/.agents/council.json` (Windows `%USERPROFILE%\.agents\council.json`)
   sets either `{"mode": "auto"}` or a pinned `reviewers` array for this machine.
   In auto mode, the coordinating model inspects the runtime's enabled providers
   (such as T3's `orchestrator_capabilities`) and selects strong models across
   at least two distinct vendors.  A pinned list replaces automatic selection
   completely; omitted providers stay out.
3. With no local file, council defaults to `{"mode": "auto"}`.

For manual setup, run this from the checkout root.  Omit `--init` to
display and validate the current setting.  On Windows use `python` or `py -3`
in place of `python3`.

```sh
python3 -IB utils/agents/skills/council/scripts/roster.py --init
```

This creates `~/.agents/council.json` with `{"mode": "auto"}` without
overwriting existing settings.  To pin specific reviewers instead, save a
`reviewers` array with at least two required models from different vendors,
using the runtime's provider instance ID for `provider`, the model maker for
`vendor`, and the model ID for `model` (plus optional `effort` and `optional`
fields).  Keep credentials out of the file.  Invalid settings stop the
review.

### Choose acceleration preferences

Try `configure accelerate so zerg uses fast mode with at most four workers`.
You can choose a provider and model together, reasoning effort, fast mode,
and a concurrent worker limit for either mode.  Use `show accelerate` to
check the result.  The [configuration guide](skills/manage-skills/references/configuration.md)
describes the JSON format for manual configuration.

Explicit task settings take precedence over `~/.agents/accelerate.json`
(Windows `%USERPROFILE%\.agents\accelerate.json`).  Unset options use the
mode's automatic choices, except that swarm asks once per operation for an
unset model or effort (or fills them from the thread and model defaults when unattended).
Acceleration leaves the active review mode, council roster, each council
reviewer's model and effort, and review requirements intact.  Missing preference files are valid defaults.

### Test the agent scripts

The [agent scripts](../../scripts/agents/) contain the shell helpers used
by deployment and diagnostics.  Helpers used by individual skills stay
inside those skills.  Run the shared tests and GitHub isolation tests
from the dotfiles root using disposable profiles.

```sh
python3 -B -m unittest discover -s scripts/agents/tests
python3 -IB -m unittest discover -s utils/agents/skills/git-host-auth/tests
```

### Who loads what

Keep shared skills in `utils/agents/skills/` and private or machine-specific
skills in `~/.agents/skills-local/`.  When adding a shared skill, include its
link, a sample request, and what it can change in this guide.

| Tool | User-level skills |
| --- | --- |
| Codex | `~/.agents/skills` and `~/.codex/skills` |
| Cursor | `~/.agents/skills`, `~/.cursor/skills`, and compatible Claude and Codex paths |
| Claude Code, and T3 Claude threads | `~/.claude/skills` |
| Antigravity, and T3 Antigravity threads | `~/.gemini/config/skills` (T3 symlinks its provider `config/skills` here) |
| OpenCode, and T3 OpenCode threads | `~/.agents/skills`, `~/.claude/skills`, and `~/.config/opencode/skills` |
| GitHub Copilot | `~/.agents/skills` and `~/.copilot/skills` |
| [Pi](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/skills.md) | `~/.agents/skills` and `~/.pi/agent/skills` |
| Cursor built-ins | `~/.cursor/skills-cursor/` is specific to Cursor.  T3 Claude threads don't see these skills. |

OpenCode's provider config is separate, but its
[skill discovery](https://opencode.ai/docs/skills/) includes the shared
directories.  [Cursor](https://cursor.com/docs/skills) and
[Copilot](https://docs.github.com/en/copilot/concepts/agents/about-agent-skills)
also discover `~/.agents/skills` directly.

The skill manager uses the same layout on macOS, Omarchy, and Windows.

- For existing directories at `~/.claude/skills` or `~/.gemini/config/skills`,
  deployment adds individual links alongside package-managed skills.
- Missing directories link to `~/.agents/skills`.  While a skill source is
  held for repair, deployment waits to create them.  Deployment preserves
  custom symlinks, so check their targets if skills are missing.

T3 supplies the Antigravity ACP runtime.  The shared skills path works with
that runtime even when the standalone Antigravity CLI is absent.

An open project's `.claude/skills/` or `.agents/skills/` can also supply
skills independently of the user-level setup.

### T3 Code and OpenRouter

Configure OpenRouter in OpenCode with `/connect`, then use **OpenCode
threads** in T3.  No custom Claude provider or isolated `CLAUDE_CONFIG_DIR`
is needed.  See the [T3 Code setup guide](../t3-code/README.md).
