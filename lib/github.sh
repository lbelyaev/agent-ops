#!/usr/bin/env bash
# GitHub App user-token helpers (device flow). Sourced after common.sh and secrets.sh.
# The app needs "Device Flow" enabled. No client secret is used or stored.

AO_GITHUB_URL="${AGENT_OPS_GITHUB_URL:-https://github.com}"
AO_TOKEN_KEY="github-user-token"

ao_gh_oauth() { # ao_gh_oauth <path> <name=value>...
  local path="$1"; shift
  local n=$# kv
  # Turn each name=value into "--data-urlencode name=value" without arrays (bash 3.2).
  for kv in "$@"; do
    set -- "$@" --data-urlencode "$kv"
  done
  shift "$n"
  curl -fsS --max-time 20 -X POST -H 'Accept: application/json' "$@" "$AO_GITHUB_URL$path"
}

# Store the token response as one JSON blob, with an absolute expiry time.
ao_gh_store() { # ao_gh_store <response json>
  local now blob
  now="$(date +%s)"
  blob="$(printf '%s' "$1" | jq -c --argjson now "$now" \
    '{access_token: .access_token,
      refresh_token: (.refresh_token // ""),
      expires_at: (if .expires_in then ($now + .expires_in) else 0 end)}')"
  if [ -z "$(printf '%s' "$blob" | jq -r '.access_token // empty')" ]; then
    ao_die "GitHub returned no access token"
  fi
  ao_secret_set "$AO_TOKEN_KEY" "$blob"
}
