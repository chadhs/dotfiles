# Draft, publish, or update a PR

## Prepare the description

Read the diff against the intended base, the ticket if available, and the
repository template.  For updates, read the existing description first.
Use [formal sentence case](../../communication-style/SKILL.md)
and follow [no-coauthor](../../no-coauthor/SKILL.md).

**Ticket first.** Start both the title and the first line of the description
with the same ticket name, before any heading.  If only the key is known,
use it as the prefix.  If both are known, keep the key after the name.
Use the prefix once per field, including on updates.  Without a ticket,
start directly with a clear title and purpose.  Never invent a ticket or
use a branch slug as a substitute.  Edit only the requested fields.

**Title.** State the outcome briefly.  If the ticket name already says it,
avoid repeating it.

**Description.** Keep required template sections.  Without a template, use
one short paragraph explaining the problem and what changes for the
affected person, followed by **Local verification**.  Skip file inventories
and empty sections.  Add a review pointer, rollout risk, or open decision
only when it helps the reviewer act.

## Show what was tested

- Give the strongest [local evidence](../../engineering-standards/SKILL.md#verify-the-final-change) in one or two short bullets.  Name the scenario or command, what happened, and the tested revision.  For a bug, show the failure before and the result after.  Include a relevant edge case or regression check when tested.
- Point directly to the proof.  A short output excerpt or observed result can stand alone.  Link longer evidence.  Report CI separately and link the run when available.  Label failed, pending, or untested work.  For description-only edits, use existing evidence and state any gaps.  Never present CI as local testing.
- Embed a screenshot of the running app when it makes the change easier to judge.  Use before/after images only for useful comparisons and a short recording for motion or timing.  Skip visuals when a response, output, or resulting state proves the point more clearly.
- Use safe sample data, inspect captures for sensitive information, and share only when authorized.  Give visuals short captions and descriptive alt text.  Prefer durable host attachments accessible to reviewers.  Keep local paths out of published links.  If useful evidence can't be shared, give a short reproducible check.

Preview the text and stop for a local draft.

## Publish or update

Apply the [write checks](../SKILL.md#before-a-write) before each change.
Confirm any required runtime linking can respect the same account boundary
before publishing.  Create new PRs as drafts by default.  When publication
requires an authorized push, use the checkout's configured SSH transport
and confirm the published head.  Never push for a description edit alone.
Use the verified host CLI with the correct repository, head, base, and
draft state.  Check the live result before retrying.

Before updating, reread the live body.  Preserve reviewer notes, required
sections, valid attachments, and concurrent edits.  Change only the
authorized fields that still differ.  After a follow-up push, replace
stale claims, results, and screenshots.  Verify the resulting head,
draft status, and rendered description through the host.  Check links,
images, and captions.  Fix and recheck problems within scope.  Disclose
anything that couldn't be verified.

For a standalone creation, follow [browser handoff](../SKILL.md#browser-handoff).
For a story or follow-up push, return the verified result to the caller.
