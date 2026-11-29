# agent-ops

A small, local toolkit for running several CLI coding agents (Claude Code, Codex,
or anything else that runs in a terminal) as a team. It gives each agent an
identity and a mandate, a reliable inbox, its own git identity and GitHub
credentials, and a command guard. It is a set of bash scripts with no daemon.

Status: baseline. It covers agent lifecycle, messaging, credentials and the
guard. See "Not included yet" for what is missing.

## Ideas

- **Workspace.** A silo: one set of agents, credentials, rules and state. A
  workspace can span several GitHub orgs. Nothing is shared between workspaces.
- **Agent.** Has an id (`dev-codex-2`), a role, a parent, and a mandate. Roles:
  `advisor`, `coordinator`, `dev`, `reviewer`.
- **Identity comes from the launcher.** An agent never names itself. `spawn`
  mints the id, and every script reads the sender from the environment.
- **Code and state are separate.** This repository is code. All state lives
  under `~/.local/state/agent-ops/<workspace>/`.
- **Messages are files.** Each agent has an inbox with `tmp/`, `new/`, `cur/`
  and `done/`. Delivery is a rename, so it is atomic and survives a crash.

## Requirements

bash 3.2 or newer, git, jq, curl. tmux to run agents. The GitHub CLI (`gh`) if
agents use GitHub. Developed for macOS and Linux.

## Quick start

    ./install
    export PATH="$PWD/bin:$PATH"

    agent-ops workspace-add acme
    export AGENT_WORKSPACE=acme
    $EDITOR ~/.local/state/agent-ops/acme/workspace.toml   # person, git_email, client id

    agent-ops login                       # once per workspace, GitHub App device flow
    agent-ops link                        # skills and the guard hook into the workspace's harnesses
    agent-ops spawn advisor claude --parent owner   # your conversation partner
    agent-ops status
    tmux -L ao-acme attach -t advisor-claude-1      # or in your own terminal: agent-ops run advisor-claude-1

You talk only to the advisor. It starts the coordinator
(`agent-ops spawn coordinator claude`), and the coordinator starts the lanes
(`agent-ops spawn dev codex`, `agent-ops spawn reviewer claude`). Questions travel
up through each agent's parent, so everything that needs you reaches the advisor.

## Commands

| Command | What it does |
|---|---|
| `agent-ops workspace-add <name>` | Create a workspace state root |
| `agent-ops spawn <role> <harness>` | Create an agent and start it in tmux (`--parent <id\|owner>`, `--no-start` to only create it) |
| `agent-ops link` | Link the skills and install the guard hook into the workspace's Claude and Codex folders. Safe to re-run |
| `agent-ops attach <agent> <repo>` | Give an agent a git worktree of a repository |
| `agent-ops retire <agent>` | Stop an agent, remove its worktrees, archive its state |
| `agent-ops status` | Agents, liveness and inbox counts |
| `agent-ops doctor` | Check dependencies and workspace health |
| `lane-send <to> <type> --body "<text>"` | Send a message (also takes a file, or `-` for stdin) |
| `lane-wait` | Return the next message; redelivers until acknowledged |
| `lane-ack <msg-id>` | Mark a message handled |
| `agent-ops login` / `token` | GitHub App device-flow login, and a fresh token |
| `agent-ops guard` | Command guard for harness hooks |

Message types: `goal priority decision answer item go rework review verdict plan
pr-ready question on-you report blocked stop note`.

## State layout

    ~/.local/state/agent-ops/<workspace>/
      workspace.toml      config: person, lane cap, guard mode, harness commands
      goals.md            owner-only
      agents/<id>/
        identity.json     id, role, parent, person, repos, memory commit
        mandate.md        what this agent may and may not do
        gitconfig         git identity and credential helper for this agent
        inbox/{tmp,new,cur,done}/
        log/              sessions.log
        ws/               working directory; AGENTS.md, CLAUDE.md, worktrees
      owner/inbox/        messages for the person
      memory/             git repository: rules/, facts/, handoff/
      policy/             extra guard rules for this workspace
      harness/            per-workspace config directories for claude, codex, gh
      log/                messages.jsonl, guard.jsonl
      _archive/           retired agents

Only `spawn` creates a folder under `agents/`, and only `retire` removes one.
Every other command refuses an id that does not already exist.

## How an agent is started

`agent-ops run` starts the harness from an empty environment and adds back only
what an agent needs. In particular:

- `AGENT_ID`, `AGENT_ROLE`, `AGENT_PARENT`, `AGENT_SESSION`, `AGENT_WORKSPACE`.
- `GIT_CONFIG_GLOBAL` points at the agent's own git config. Commits are authored
  as the agent id. SSH remotes are rewritten to HTTPS, and git asks
  `agent-ops git-credential` for a token.
- `GH_CONFIG_DIR`, `CLAUDE_CONFIG_DIR` and `CODEX_HOME` point inside the
  workspace, so the personal `gh` login and personal harness settings are not
  used. You log in to each harness once per workspace.
- A `gh` wrapper is first on `PATH` and supplies the workspace token per call.
- Tokens from your shell (`GH_TOKEN`, `GITHUB_TOKEN`, the SSH agent) are dropped.
  List anything an agent does need in `env_pass`.

## GitHub credentials

Agents act through a GitHub App using a per-person user token, so their work
shows as "you, via the app" and is limited to the app's permissions and the
repositories it is installed on.

1. Create a GitHub App in your org with Device Flow enabled. Suggested
   repository permissions: Contents, Pull requests and Issues read/write;
   Actions and Checks read-only. Leave Workflows and Administration off.
2. Install it on the repositories that belong to the workspace.
3. Put its client ID in `workspace.toml` and run `agent-ops login`.

No client secret or private key is used. Tokens are stored in the macOS
Keychain, or in owner-only files where there is no Keychain.

## The guard

`agent-ops guard` is a PreToolUse hook. It reads the shell command a harness is
about to run and checks it against `policy/all.deny` plus the file for the
agent's role. Rules are one per line, in one of two forms:

    <extended regex> ## <reason>                       block when the command matches
    <extended regex> !! <extended regex> ## <reason>   block when the first matches and the second does not

Rules see each command the way the shell runs it: quotes are removed, each
command in a pipeline or list is checked on its own, text inside an argument
(a message, a body, a heredoc) never looks like a command, scripts run with
`sh -c`, `eval` or `$( )` are checked too, and prefixes such as `env` or `sudo`
and git/gh options before the subcommand are dropped. Anchor command rules
with `^`.

The second form expresses "only with": for example, the coordinator may merge
only when the command pins the reviewed head with `--match-head-commit <sha>`
(or `-f sha=<sha>` on the REST merge call). GraphQL merge mutations are refused
for every role, since a pin in GraphQL text cannot be told apart from a comment.
Nobody edits or deletes comments, and nobody force pushes (`--force`, `-f`, or a
`+` refspec); use `--force-with-lease` on your own branch.

- `guard_mode = "warn"` logs what would be blocked to `log/guard.jsonl`. Start here.
- `guard_mode = "enforce"` blocks with exit code 2.
- No role or no workspace always blocks.

`agent-ops link` installs the hook for both harnesses: `harness/claude/settings.json`
(on shell commands) and `harness/codex/hooks.json`. It keeps whatever else those
files contain. `hooks/claude-settings.example.json` shows the Claude entry.

Codex runs a new or changed hook only after you approve it once. After `link`,
start `codex` with `CODEX_HOME=<workspace>/harness/codex` and accept the hook
before you spawn Codex agents; until then a Codex agent runs without the guard.

The guard matches text. It catches mistakes, not a determined bypass. The real
limits are the app's permissions and your repository ruleset.

## Limits to know about

- Agents run as your OS user. The clean environment makes the right path the
  default; it does not stop an agent from reading files in your home directory.
  For that, run each workspace as a separate OS user or in a container.
- `lane-wait` polls every two seconds. That is deliberate: a lost wake-up costs
  seconds and never a message.
- An idle interactive harness does not notice new mail, so `lane-send` types one
  content-free line into the recipient's tmux pane telling it to run
  `lane-wait --once`. `--no-nudge` skips it. Messages to the owner never nudge.
- Agents never ask the owner directly. Questions, blockers and `on-you` items go
  to the agent's parent; only the advisor talks to the owner.

## Folder trust

Claude Code and Codex ask once per folder whether to trust it, and that prompt
appears in an agent's terminal, which nobody watches. Set
`trust_agent_folders = true` in `workspace.toml` to grant it up front: `spawn`
then records trust for each new agent's own folder (`agents/<id>/ws`) in the
workspace's Claude (`.claude.json`) and Codex (`config.toml`) config, keeping
everything else in those files. It is off by default; turning it on is the
owner's decision.

The two writes are all or nothing. They run under a workspace lock with both
files backed up, and any failure or interruption (an error, Ctrl-C, SIGTERM)
restores both and leaves no agent behind. Known limit: `kill -9` or a power loss
in the middle of the write can leave `.claude.json.bak.<pid>` or
`config.toml.bak.<pid>` next to the configs; restore them by hand.

## Not included yet

- Tracker adapters (GitHub Issues, Jira) and item records.
- Watchers for CI and review requests, and their service definitions.
- A merge queue with a pre-merge hook, for private repositories on plans without
  GitHub's native queue.
- Workspace packs (`workspace-add --pack <repo>`) for private rules, policies and skills.
- Artifact publishing, container or separate-user isolation, and running the
  coordinator on another machine.

## Tests

    tests/run

No network and no real harness is needed. Agents are `sleep`, and a fake `curl`
stands in for GitHub.

## Licence

MIT. See `LICENSE`.
