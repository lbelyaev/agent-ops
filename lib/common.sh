#!/usr/bin/env bash
# Shared helpers. Sourced by libexec/* scripts. Written for bash 3.2 (macOS default).
set -euo pipefail

: "${AO_HOME:?AO_HOME is not set (run through bin/agent-ops)}"
AO_STATE="${AGENT_OPS_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/agent-ops}"

AO_ROLES="advisor coordinator dev reviewer"
AO_MSG_TYPES="goal priority decision answer item go rework review verdict plan pr-ready question on-you report blocked stop note"

ao_die()  { printf 'agent-ops: %s\n' "$*" >&2; exit 1; }
ao_warn() { printf 'agent-ops: %s\n' "$*" >&2; }
ao_need() { command -v "$1" >/dev/null 2>&1 || ao_die "missing dependency: $1"; }
ao_now()  { date -u +%Y-%m-%dT%H:%M:%SZ; }

ao_uuid() {
  if command -v uuidgen >/dev/null 2>&1; then
    uuidgen | tr 'A-Z' 'a-z'
  elif [ -r /proc/sys/kernel/random/uuid ]; then
    cat /proc/sys/kernel/random/uuid
  else
    ao_die "no uuid source (need uuidgen)"
  fi
}

# Lowercase letters, digits and single dashes. Rejects flags, numbers-as-names
# are allowed only as part of a longer id, and nothing starting with a dash.
ao_valid_id() {
  if [[ "$1" =~ ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ ]] && [ "${#1}" -le 64 ]; then
    return 0
  fi
  return 1
}

ao_in_list() { # ao_in_list <word> <space separated list>
  local w="$1" x
  for x in $2; do
    if [ "$x" = "$w" ]; then return 0; fi
  done
  return 1
}

# Workspace root. Fails unless AGENT_WORKSPACE names an existing workspace.
ao_ws() {
  if [ -z "${AGENT_WORKSPACE:-}" ]; then ao_die "AGENT_WORKSPACE is not set"; fi
  ao_valid_id "$AGENT_WORKSPACE" || ao_die "invalid workspace name: $AGENT_WORKSPACE"
  local d="$AO_STATE/$AGENT_WORKSPACE"
  if [ ! -f "$d/workspace.toml" ]; then
    ao_die "unknown workspace: $AGENT_WORKSPACE (run: agent-ops workspace-add $AGENT_WORKSPACE)"
  fi
  printf '%s\n' "$d"
}

# Directory of an existing agent. Never creates anything.
ao_agent_dir() {
  local id="$1" ws
  ws="$(ao_ws)"
  ao_valid_id "$id" || ao_die "invalid agent id: $id"
  if [ ! -f "$ws/agents/$id/identity.json" ]; then ao_die "unknown agent: $id"; fi
  printf '%s\n' "$ws/agents/$id"
}

ao_ident() { # ao_ident <agent> <jq filter>
  local d
  d="$(ao_agent_dir "$1")"
  jq -r "$2" "$d/identity.json"
}

# Flat "key = value" reader for workspace.toml. Keys are [a-z0-9_].
ao_conf() { # ao_conf <key> [default]
  local key="$1" def="${2:-}" ws val
  ws="$(ao_ws)"
  val="$(sed -n "s/^[[:space:]]*${key}[[:space:]]*=[[:space:]]*//p" "$ws/workspace.toml" | sed -n 1p)"
  case "$val" in
    \"*) val="${val#\"}"; val="${val%%\"*}" ;;
    *)   val="${val%%#*}"; val="$(printf '%s' "$val" | sed 's/[[:space:]]*$//')" ;;
  esac
  if [ -n "$val" ]; then printf '%s\n' "$val"; else printf '%s\n' "$def"; fi
}

# mkdir-based lock. Breaks locks older than one minute (holder died).
ao_lock() { # ao_lock <lockdir> [max tries of 0.1s]
  local l="$1" max="${2:-100}" i=0
  while ! mkdir "$l" 2>/dev/null; do
    if [ -n "$(find "$l" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then
      rmdir "$l" 2>/dev/null || true
      continue
    fi
    i=$((i + 1))
    if [ "$i" -gt "$max" ]; then ao_die "lock timeout: $l"; fi
    sleep 0.1
  done
}
ao_unlock() { rmdir "$1" 2>/dev/null || true; }

ao_tmux() { tmux -L "ao-$AGENT_WORKSPACE" ${1+"$@"}; }

ao_tmux_alive() { # ao_tmux_alive <agent>
  command -v tmux >/dev/null 2>&1 || return 1
  ao_tmux has-session -t "=$1" 2>/dev/null
}

# Inbox directory for an agent id or for "owner".
ao_inbox() {
  local who="$1" ws
  ws="$(ao_ws)"
  if [ "$who" = "owner" ]; then
    printf '%s\n' "$ws/owner/inbox"
  else
    printf '%s/inbox\n' "$(ao_agent_dir "$who")"
  fi
}

ao_msg_header() { # ao_msg_header <file> <field>
  sed -n "1,/^$/s/^$2: //p" "$1" | sed -n 1p
}
