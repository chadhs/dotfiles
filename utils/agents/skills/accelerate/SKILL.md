---
name: accelerate
description: 'Apply swarm for thoroughness or zerg for speed to any task or phase, including mid-task requests like "swarm it", "zerg it", "swarm the review", or "accelerate using swarm".  Switch modes on request.  Questions, examples, and quoted commands do not activate a mode.'
---

# Accelerate

For `configure accelerate` or `show accelerate`, use
[manage-skills](../manage-skills/SKILL.md) without dispatching workers.

## Select the operation and mode

Use the user's request to identify the underlying operation and the mode.
Accept either mode before a task, as in `swarm plan story ABC-123` or
`zerg summarize these notes`.  No story or ticket is required.

- **Mid-task.** In `swarm it` or `zerg it`, "it" means the current operation.  Apply the latest choice to the remaining work.  Keep decisions, completed work, and valid evidence.  Reuse useful work in progress.  Change assignments only when needed, and stop the previous writer before transferring ownership.
- **One phase.** `swarm the review` changes only the review.  Resume the prior mode afterward.  A mode expires with its operation.  Never save it as a machine preference.
- **Ambiguity.** If there is no clear active task or `accelerate` gives no clear priority, ask which task or mode the user means before dispatch.  Never infer a mode from task content, a discussion, or an example.

## Preserve the task's limits

Follow the underlying skill and the user's latest scope, including a pause
or downgrade.  Planning, audits, and watches stay read-only.  A local fix
stays local.  Neither mode authorizes publication or merging.  Keep all
required tests, reviews, approvals, and waits.  Preserve the active review
mode (default single independent review or opt-in [council](../council/SKILL.md)),
reviewer selection, effort, and independence wherever those reviews apply.
Acceleration alone never activates council.  Neither mode, its saved
settings, nor an answer to swarm's model question changes a council
reviewer's selection, model, or effort.  Only an explicit user choice for
council or a council reviewer changes a council reviewer's model.  Council
reviewer effort follows the [council effort order](../council/SKILL.md#select-reviewers),
where a story-wide effort also applies.  The default single review keeps
story's reviewer rule: the implementing model (or the active session's model
for an existing PR without an implementation step) unless the user names a
review model.

## Apply machine preferences

Before dispatch, run `python3 -IB ../manage-skills/scripts/manage.py show accelerate`
from this skill's directory (use `python -IB` or `py -3 -IB` on Windows).  The [manager](../manage-skills/scripts/manage.py)
reads `~/.agents/accelerate.json`.  A missing file or empty mode uses the
defaults below.  Stop on invalid settings and report the issue.

Honor the user's explicit choices and limits first.  Then apply the selected
mode's saved provider and model pair, effort, fast mode (`fast`), and
concurrent worker cap (`max_workers`).  A saved `fast: false` disables
priority service even in zerg mode.  Use the defaults below for remaining
choices.  Preserve the active review mode, council settings, and all runtime limits.

Check the runtime's available models and options, apply choices per task,
and verify reported settings.  A task-wide model restriction includes
synthesis.  If the coordinator cannot switch, delegate the restricted work
to an allowed model and handle only coordination where permitted.  Report
unavailable required settings or reviews and stop the affected step.
Never silently substitute an unavailable selection.
Leave accounts, billing arrangements, and saved settings unchanged.

## Swarm

Prioritize correctness and completeness over cost and elapsed time.

**Confirm models first.**  When swarm starts, before dispatching
swarm-controlled work (keep work already in progress), resolve the model and
effort field by field for each phase swarm covers: apply explicit user
choices, then saved `swarm` settings.  Swarm controls only the fields still
unset.  Required reviewers, default or council, are never swarm work.  In a
review phase, swarm controls only the extra review assignments it adds.  If
any controlled field is unset, ask one question covering all of them for
every later swarm-controlled phase of the operation.  Phases outside swarm
keep their own settings.  Skip the question when swarm controls no unset
field, such as `swarm the review` adding nothing beyond the required reviewers.

- Recommend the thread's current model.  For effort, recommend the thread's current reasoning level when the runtime reports it and the chosen model supports it, otherwise that model's default, and say which applies.  If the user picks a model without an effort, apply this rule without asking again.
- Offer one alternative: the strongest suitable catalog model at maximum supported reasoning when both fields are unset (GPT-6.3 Astra is an example), the strongest suitable model with the set effort when only the model is unset, or the chosen model's maximum when only effort is unset.  Omit it when it matches the recommendation.  Invite any other catalog choice.
- The answer is a swarm choice for this operation, including when swarm resumes after a phase in another mode.  It isn't a story-wide or council setting, and it expires with the operation.  Don't ask again during the operation; a later user choice replaces it.  Workers never ask.
- In an unattended run (a scheduled task, delegated child, or headless run with no interactive user), fill only the unset fields using the recommendation rule above, without asking, and report the choice.

Define what proves success and start as many useful independent
assignments as capacity allows.  Have specialists
explore alternatives, challenge assumptions independently, and look for
missed cases.  Run additional passes in waves if needed.  Test competing
claims against the source and seek independent scrutiny of the highest-risk
decisions within the workflow's review limits.

## Zerg

Minimize elapsed time.  Choose the fastest capable models and enable fast
mode or priority service where supported and permitted.  Lower reasoning
alone doesn't enable fast mode.  If unavailable, use the fastest allowed
configuration and report the limitation.  Start the critical path immediately.
Split independent work into small assignments, fill available slots, and
dispatch newly unblocked tasks as results arrive.  Handle tiny tasks locally
when coordination takes longer.  Escalate a stuck assignment to a stronger
permitted model when that saves time.  Parallelize independent checks.

## Coordinate and verify

1. Give each worker a concrete result to return, necessary context, constraints, ownership, and a completion check.  Require evidence and blockers.  Forbid further delegation, external actions, and edits outside the assignment.  Never share credentials.
2. Keep investigations read-only.  For authorized changes, assign one writer per file or shared resource, including generated outputs.  The coordinator owns integration, [Git identity checks](../git-host-auth/SKILL.md), and any authorized publication.
3. Work alongside the team.  Cover failed assignments and do permitted work locally if delegation is unavailable.  Report meaningful limitations.  Never count a self-check as an independent review.
4. Verify the combined result against the acceptance criteria, including interactions between assignments.  Fix verified gaps within scope and repeat affected checks.  Stop at the requested endpoint and report the outcome, evidence, and remaining risks.
