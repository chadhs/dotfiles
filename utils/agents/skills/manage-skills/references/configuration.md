# Configure this machine

Use [manage.py](../scripts/manage.py) with the Python command from
[manage-skills](../SKILL.md#choose-the-action).  Never change provider
accounts, run a review, start workers, or save credentials or prompts.

1. Read `show council` or `show accelerate` first.  For an inspection or a one-off override, stop without saving.  Preserve existing choices outside the requested change.
2. For requested provider, model, effort, or fast mode changes, check the runtime catalog for exact IDs and supported options.  If unavailable, ask only for missing IDs and label access unverified.  A worker cap alone needs no model selection.  Leave live provider availability checks to review time.
3. Ask only about unresolved choices.  Offer the current selection and feasible alternatives.  Show the proposed settings before saving when the user has not specified them completely.  Cancellation, missing answers, or choosing to keep an already-saved file requires no write; confirming **Auto** for an unconfigured preference persists it so setup stops prompting.
4. Supply the selection as JSON on standard input to `configure council` or `configure accelerate`.  Exclude the report's `source` field.  Verify the returned settings and location.  A malformed file requires an explicit replacement decision.  Never edit through a symlink.

## Council

Write only `~/.agents/council.json`.  It accepts two formats:

1. **Auto mode (recommended default):** `{"mode": "auto"}`.  Save with no follow-up effort prompt; at council time, the coordinating model picks at least two distinct vendors from the runtime's enabled providers and models.
2. **Pinned roster:** `{"reviewers": [...]}` with at least two distinct required models from different vendors.  A router can serve multiple vendors.  Keep the chosen provider instance for each reviewer.  Include `provider`, `vendor`, and `model` plus optional `effort` and `optional` fields.  When interactively pinning reviewers during `setup skills` or `configure council`, ask for each selected reviewer's reasoning level using that model's supported catalog options, omitting `effort` to keep the runtime default.  Never add an unrequested provider or switch accounts.

Save the complete choice (`{"mode": "auto"}` or a full `reviewers` array).  Keep [one-off choices](../../council/SKILL.md#select-reviewers) temporary.

## Accelerate

Write only `~/.agents/accelerate.json`.  Send just the requested changes
under `swarm` or `zerg`.  Each mode accepts
a paired `provider` and `model`, an `effort` ID, a boolean `fast`, and a
positive integer `max_workers`.  Omitted fields keep existing preferences
or use the [mode's defaults](../../accelerate/SKILL.md).  An explicit empty
object such as `{"zerg": {}}` restores automatic choices for that mode.
For swarm, an unset model or effort means an interactive swarm operation
asks once, and an unattended one fills it from the thread or the model's
defaults.  Saving the `provider` and `model` pair skips the model part, and
saving `effort` skips the effort part.

For example, a user starting with defaults could request a four-worker
swarm and a six-worker zerg with fast mode enabled.

```json
{
  "swarm": {"max_workers": 4},
  "zerg": {"max_workers": 6, "fast": true}
}
```

Explicit task limits and choices take precedence over these preferences.  Keep
council reviewers and review requirements independent.
