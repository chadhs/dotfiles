# Configure this machine

Use [manage.py](../scripts/manage.py) with the Python command from
[manage-skills](../SKILL.md#choose-the-action).  Never change provider
accounts, run a review, start workers, or save credentials or prompts.

1. Read `show council` or `show accelerate` first.  For an inspection or a one-off override, stop without saving.  Preserve existing choices outside the requested change.
2. For requested provider, model, effort, or fast mode changes, check the runtime catalog for exact IDs and supported options.  If unavailable, ask only for missing IDs and label access unverified.  A worker cap alone needs no model selection.  Leave subscription checks to review time.
3. Ask only about unresolved choices.  Offer the current selection and feasible alternatives.  Show the proposed settings before saving when the user has not specified them completely.  Cancellation, missing answers, or choosing to keep current settings requires no write.
4. Supply the selection as JSON on standard input to `configure council` or `configure accelerate`.  Exclude the report's `source` field.  Verify the returned settings and location.  A malformed file requires an explicit replacement decision.  Never edit through a symlink.

## Council

Write only `~/.agents/council.json`.  Use the [shared roster](../../council/assets/defaults.json)
format with one `reviewers` array.  Require at least two distinct required
models from different vendors.  A router can serve multiple vendors.
Keep the chosen provider instance for each reviewer.  Include `provider`,
`vendor`, and `model` plus optional `effort` and `optional` fields.
Omit effort for the runtime default.  Offer optional `latest-opus` only
through a Claude subscription.  Never add an unrequested provider or
fall back to API billing.

Save the complete roster.  To resume following shared defaults on request,
move the local file aside without overwriting an existing backup, then
verify the source.  Keep [one-off choices](../../council/SKILL.md#select-reviewers)
temporary.

## Accelerate

Write only `~/.agents/accelerate.json`.  Send just the requested changes
under `swarm` or `zerg`.  Each mode accepts
a paired `provider` and `model`, an `effort` ID, a boolean `fast`, and a
positive integer `max_workers`.  Omitted fields keep existing preferences
or use the [mode's defaults](../../accelerate/SKILL.md).  An explicit empty
object such as `{"zerg": {}}` restores automatic choices for that mode.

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
