---
name: finish-story
description: Apply automatically when implementing or resuming a story or ticket, including on an existing branch or worktree. Also apply when drafting, creating or updating a pull request (PR) or merge request (MR), including standalone description edits. Cover self-review, local smoke testing, regression prevention, readable descriptions and relevant screenshots.
---

# Finish a story

For a standalone PR/MR description task, use only the checklist below. Respect requests limited to setup, planning, review, status or a local commit. This skill grants no publishing, merge, deployment or team-policy permissions.

## PR and MR descriptions

Apply this checklist to drafts, new PRs/MRs and updates, including follow-up pushes. Follow the repository template and use `unslop` for the writing.

1. **Start from the current diff.** For updates, read the live description first. Preserve reviewer notes, required sections and valid attachments. Refresh stale claims and decisions. Tie test results to the revision actually tested and flag pending checks.
2. **Write for a human reviewer.** Give new PRs/MRs a specific title. Keep the title for description-only edits. Lead with who is affected, the problem and what changes for them. Link to the key files or lines where review should start. Surface rollout risks and open decisions. Summarize verification up front and put lengthy commands and logs in collapsible sections where supported.
3. **Show the changed behavior.** For UI changes, always embed relevant screenshots from local smoke testing of the running app. Lead with the most useful view. Use before/after pairs when the difference matters. Give each image a short caption and descriptive alt text. Reuse accurate captures and replace outdated ones. For nonvisual changes, show the relevant response, output or resulting state.
4. **Share safely.** Use synthetic data and inspect captures for sensitive information. Prefer native host attachments with the repository's access controls. Embed durable URLs that reviewers can open. Keep local paths out of image links. If capture or sharing is blocked, explain the gap and give reproducible verification steps.
5. **Check the rendered result.** After publishing, reopen the PR/MR. Can a reviewer quickly tell what changed, where to look and what needs a decision? Verify that links work, images load and captions match the current behavior. Fix problems and recheck. For a local draft, preview it and flag anything that still needs publication.

## Story workflow

At kickoff or on resuming implementation, read the repo's engineering contract and the story's acceptance criteria. Identify the local entry point and evidence needed while there is still time to collect it (especially a reproducer before a bug fix). Follow the repo's test, review, and artifact-handling conventions. Use the existing issue or PR as the record.

Run the following as the work reaches handoff, without waiting for a separate finish request.

1. **Review the complete diff against the intended base.** Include pending local changes intended for the story. Trace affected callers and sibling paths against the acceptance criteria. Resolve findings, then recheck the fixes and affected behavior. Broaden the review if the scope or risk changed.
2. **Run the applicable checks.** Inspect the output. Diagnose failures, fix their cause and rerun. Record the tested revision, command and meaningful counts/results. Refresh affected evidence after edits.
3. **Smoke-test locally through the real entry point.** On the development machine, exercise the changed behavior and a nearby path at risk. Record the steps, expected outcome, and observed result. For UI changes, use the running application and capture captioned screenshots of the decisive states. Add a short video when sequence or timing matters. For an API, job, or CLI, capture the response or resulting state. For documentation, follow the changed instructions or verify their references. Use safe example data and repo-approved storage. Provide reviewer-accessible evidence when sharing is authorized.
4. **Prevent each confirmed miss from recurring.** Identify which check would have caught the failure class. Add or strengthen the smallest in-scope guard and demonstrate that it catches the original failure and passes with the fix. When an existing check was skipped, correct how it is run. When automation is impractical, record a repeatable manual check. Bring changes requiring team policy or wider scope to the owner with the reason and proposed check.
5. **Prepare the handoff.** Pair each acceptance criterion with its result and evidence, including local smoke and self-review findings. For a PR/MR, follow the [description checklist](#pr-and-mr-descriptions). Keep unpublished drafts local.
6. **Close the CI and review loop.** For an authorized PR/MR, follow required CI and review feedback through resolution after publishing. Check the final revision and applicable merge candidate. Update the description with the CI link, results and any blocked or pending checks. Report the story ready only when the applicable gates and the evidence support it.
7. **Show the user how to verify locally.** In every story handoff, include a “Verify locally” section directly in the final reply. Give short, numbered steps based on the local smoke test. Start from the story's actual checkout and include any prerequisites, copy-ready commands, URL, role, or sample input needed to repeat the check. Describe the exact action and what the user should see for the changed behavior and the nearby regression check. Choose a fresh example if the smoke test already changed the sample data. Label any step you could not exercise and explain what prevented verification.
