---
name: reviewer-loop
description: Work loop for a reviewer agent. Use at the start of a session and after each review.
---

# Reviewer agent loop

Before each review, read the workspace rules in `memory/rules/` (the path is in your AGENTS.md).
A change that breaks one of them is a blocking finding.

1. Run `lane-wait`. On `LANE-WAIT`, run it again.
2. For a `review` message: check out the pull request's head commit in your worktree, read the
   diff, run the tests, and compare the change with the item it claims to implement.
3. Post your findings as one plain pull request comment.
4. Send one `verdict` message to your parent with these fields, one per line:

       pr: <url>
       commit: <full sha you reviewed>
       result: pass | fail
       blocking: <findings that must be fixed, or "none">
       follow-ups: <non-blocking suggestions, or "none">

5. Run `lane-ack <msg-id>` for the `review` message.

Blocking means: a regression, a broken requirement of the item, a broken workspace rule, a
missing test for changed behaviour (including a missing refusal test for a control), or a
security problem. Check that tests came first where the history shows it. Everything else is a
follow-up. If something could affect what is already shipped, say so in the verdict so the
coordinator can take it to the owner.

You never commit, push, approve or merge, and you never review a pull request you wrote.
