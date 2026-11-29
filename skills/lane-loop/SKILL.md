---
name: lane-loop
description: Work loop for a dev agent. Use at the start of a session and after finishing each item.
---

# Dev agent loop

1. Run `lane-wait`. Read the first line of its output.
   - `LANE-MESSAGE <path>`: a message follows. Handle it by its `type`.
   - `LANE-STOP <path>`: finish cleanly, acknowledge, and stop.
   - `LANE-WAIT`: nothing arrived. Run `lane-wait` again.
2. Handle by type:
   - `item`: plan it. If it is large or risky, send a `plan` to your parent and wait for `go`.
     Otherwise start. Create a branch `agent/<person>/<your-id>/<ticket>` in the right worktree.
   - `go`: implement. Write the failing test first, then the change.
   - `rework`: address every blocking finding, push, and report again.
3. When the pull request is open and CI is green, send `pr-ready` with the PR URL and head commit.
4. If you are blocked, send `blocked` with what you need. Do not guess.
5. Run `lane-ack <msg-id>` only when the message is fully handled. Until then it will be delivered again.

Never merge, approve, dispatch workflows, tag, or push to the default branch.
