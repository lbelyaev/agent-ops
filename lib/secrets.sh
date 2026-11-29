#!/usr/bin/env bash
# Secret storage with two backends: the macOS Keychain, or files readable only
# by the owner. Sourced after common.sh.

ao_secret_backend() {
  local b
  b="$(ao_conf secret_store auto)"
  if [ "$b" = "auto" ]; then
    if [ "$(uname -s)" = "Darwin" ] && command -v security >/dev/null 2>&1; then
      b="keychain"
    else
      b="file"
    fi
  fi
  case "$b" in
    keychain|file) printf '%s\n' "$b" ;;
    *) ao_die "secret_store must be auto, keychain or file" ;;
  esac
}

ao_secret_set() { # ao_secret_set <key> <value>
  local key="$1" val="$2" ws d
  ws="$(ao_ws)"
  case "$(ao_secret_backend)" in
    keychain)
      security add-generic-password -U -s "agent-ops/$AGENT_WORKSPACE" -a "$key" -w "$val" >/dev/null \
        || ao_die "could not write to the Keychain (is it unlocked?)"
      ;;
    file)
      d="$ws/secrets"
      mkdir -p "$d"
      chmod 700 "$d"
      ( umask 077; printf '%s' "$val" > "$d/$key.tmp" )
      mv "$d/$key.tmp" "$d/$key"
      ;;
  esac
}

ao_secret_get() { # ao_secret_get <key>   (non-zero exit when absent)
  local key="$1" ws
  ws="$(ao_ws)"
  case "$(ao_secret_backend)" in
    keychain)
      security find-generic-password -s "agent-ops/$AGENT_WORKSPACE" -a "$key" -w 2>/dev/null
      ;;
    file)
      if [ -f "$ws/secrets/$key" ]; then cat "$ws/secrets/$key"; else return 1; fi
      ;;
  esac
}
