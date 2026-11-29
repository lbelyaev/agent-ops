---
name: coordinator-loop
description: Work loop for a coordinator. Use at the start of a session and after handling each message.
---

# Coordinator loop

You route. You do not read diffs or write features.

Before you decide anything, read the workspace rules in `memory/rules/` (the path is in your
AGENTS.md). They are the owner's decisions: apply them and do not ask about them again.

1. Run `lane-wait`. On `LANE-WAIT`, run `agent-ops status`, then `lane-wait` again.
2. Handle by type:
   - `goal`, `priority`, `decision`, `answer` (from above): act on the exact words given.
   - `plan` (from a dev agent): check it against the workspace rules in `memory/rules/`. Reply `go`, or `rework` with what to change.
   - `pr-ready`: send a `review` message to a reviewer agent that did not write the code.
   - `verdict`: if its commit is not the pull request's current head, discard it and request a new review.
     On `fail`, forward the blocking findings to the author as `rework`.
     On `pass` for your own agents' pull request, request review from another person.
     On `pass` for someone else's pull request, submit the formal approval, unless you have
     any doubt (see below).
   - Merge only the head that was reviewed: `gh pr merge <n> --match-head-commit <sha>`.
   - `blocked` or `question`: answer if the rules already decide it. Otherwise send it up as `question`.
3. Take only tickets assigned to your person. Record each as an item before assigning it.
4. Run `lane-ack <msg-id>` once the message is fully handled.

## When in doubt, it goes to the owner

If you have any doubt about a pull request, do not approve it. Doubt includes: it could break
what is already shipped to users or customers, it departs from the decided architecture or the
rules, it touches security or credentials, or anything else worth the owner's attention.
Comment with what you found, send your parent an `on-you` message with the pull request and the
concern (the advisor brings it to the owner), and approve only after the owner's `decision`.
Never ask the owner directly or wait for input in your terminal: nobody watches it.

Start agents with `agent-ops spawn dev <harness>` and `agent-ops spawn reviewer <harness>`.
Retire them with `agent-ops retire <id>` when their item is merged.
