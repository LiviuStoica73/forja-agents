#!/usr/bin/env bash
# Owner-side provisioning of a Buzz project after install_project.sh.
# Usage: infra/buzz/agents/provision_project.sh <project> --channel <name> --repo <git-url> [options]
#   --channel <name>        Buzz channel for the project (created private if missing)
#   --repo <git-url>        (repeatable) repository mirrored into /srv/agents/<project>/repos (no remote kept)
#   --description <text>    channel / project description
#   --claude-from <project> copy secrets/claude.env from another provisioned project
#   --no-buzz-project       skip `buzz projects create`
#   --dry-run               print the plan, change nothing
# Idempotent: existing keys, channel, members, mirror and project are reused.
# Runs as owner (no sudo). Private keys are written only to 600/640 files, never printed.
set -euo pipefail

usage() { echo "usage: provision_project.sh <project> --channel N --repo URL [--repo URL2] [--description T] [--claude-from P] [--no-buzz-project] [--dry-run]" >&2; exit 2; }
project="${1:-}"; [[ -n "$project" ]] || usage
shift
channel_name=""; repo_urls=(); description=""; claude_from=""; make_project=1; dry=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --channel) channel_name="${2:?}"; shift 2 ;;
    --repo) repo_urls+=("${2:?}"); shift 2 ;;
    --description) description="${2:?}"; shift 2 ;;
    --claude-from) claude_from="${2:?}"; shift 2 ;;
    --no-buzz-project) make_project=0; shift ;;
    --dry-run) dry=1; shift ;;
    *) usage ;;
  esac
done
[[ "$project" =~ ^[a-z0-9-]+$ ]] || { echo "invalid project" >&2; exit 2; }
[[ -z "$claude_from" || "$claude_from" =~ ^[a-z0-9-]+$ ]] || { echo "invalid --claude-from" >&2; exit 2; }
[[ -n "$channel_name" && ${#repo_urls[@]} -gt 0 ]] || usage

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
roles_dir="$here/../roles"
base="/srv/agents/$project"
keys_dir="$HOME/buzz-home/projects/$project"
relay_http="${BUZZ_RELAY_URL:-https://relay-host.example.ts.net}"
relay_ws="${relay_http/#https:/wss:}"
buzz=/opt/buzz-agents/bin/buzz
admin=(docker exec forja-buzz-relay-1 buzz-admin)
[[ -f "$base/project.env" ]] || { echo "run install_project.sh first ($base/project.env missing)" >&2; exit 1; }
# shellcheck source=/dev/null
. "$base/project.env"
ROLES="${ROLES:-orch dev audit}"
CODE="${CODE:-$project}"
TITLE="${TITLE:-$project}"
description="${description:-$TITLE}"

run() { if ((dry)); then echo "[dry-run] $*"; else "$@"; fi; }
hex_of() { sed -n "s/^$1 key: *//p" | tr -d '[:space:]'; }
as_owner() { BUZZ_RELAY_URL="$relay_http" BUZZ_PRIVATE_KEY="$(tr -d '[:space:]' <"$HOME/buzz-home/owner.nsec")" "$@"; }
as_agent() { local sec="$1"; shift; BUZZ_RELAY_URL="$relay_http" BUZZ_PRIVATE_KEY="$sec" "$@"; }
json_get() { python3 -c 'import json,sys; d=json.load(sys.stdin); print(eval(sys.argv[1], {"d": d}))' "$1"; }

owner_pub="$(as_owner "$buzz" users get | json_get 'd[0]["pubkey"] if isinstance(d, list) else d.get("pubkey", "")')"
[[ "$owner_pub" =~ ^[0-9a-f]{64}$ ]] || { echo "cannot resolve owner pubkey" >&2; exit 1; }

# Claude Code's own Buzz identity (never the owner's), if it exists.
claude_pub=""
if [[ -f "$HOME/buzz-home/claude.keypair" ]]; then
  claude_pub="$(hex_of Public <"$HOME/buzz-home/claude.keypair")"
  [[ "$claude_pub" =~ ^[0-9a-f]{64}$ ]] || { echo "bad claude.keypair" >&2; exit 1; }
fi

# 1. Channel
channel_id="$(as_owner "$buzz" channels search --query "$channel_name" --exact | json_get 'd[0]["channel_id"] if d else ""')"
if [[ -z "$channel_id" ]]; then
  if ((dry)); then echo "[dry-run] create private stream channel $channel_name"; channel_id="<new>"
  else
    channel_id="$(as_owner "$buzz" channels create --name "$channel_name" --type stream --visibility private --description "$description" | json_get 'd["channel_id"]')"
  fi
fi
echo "channel $channel_name = $channel_id"

# 2. Identities, relay membership, channel membership, profile
mkdir -p "$keys_dir"; chmod 700 "$keys_dir"
declare -A pub sec
for role in $ROLES; do
  [[ -f "$roles_dir/$role.role" ]] || { echo "unknown role: $role" >&2; exit 1; }
  kf="$keys_dir/$role.keypair"
  if [[ ! -f "$kf" ]]; then
    if ((dry)); then echo "[dry-run] generate key for $role"; pub[$role]="<new>"; sec[$role]=""; continue; fi
    ( umask 077; "${admin[@]}" generate-key >"$kf.tmp" && mv -f "$kf.tmp" "$kf" ) \
      || { rm -f "$kf.tmp"; echo "generate-key failed for $role" >&2; exit 1; }
  fi
  pub[$role]="$(hex_of Public <"$kf")"; sec[$role]="$(hex_of Secret <"$kf")"
  [[ "${pub[$role]}" =~ ^[0-9a-f]{64}$ && "${sec[$role]}" =~ ^[0-9a-f]{64}$ ]] || { echo "bad keypair file for $role" >&2; exit 1; }
  rtitle="$( . "$roles_dir/$role.role"; echo "$ROLE_TITLE" )"
  if ((dry)); then echo "[dry-run] add $role to relay + channel, set profile \"$rtitle\""; else
    # Re-runs hit "already a member"; anything else is reported.
    out="$("${admin[@]}" add-member --pubkey "${pub[$role]}" 2>&1)" || \
      grep -qiE 'already|exists|duplicate' <<<"$out" || echo "WARNING relay add-member $role: $out" >&2
    out="$(as_owner "$buzz" channels add-member --channel "$channel_id" --pubkey "${pub[$role]}" --role member 2>&1)" || \
      grep -qiE 'already|exists|duplicate|conflict' <<<"$out" || echo "WARNING channel add-member $role: $out" >&2
    as_agent "${sec[$role]}" "$buzz" users set-profile --name "$rtitle" \
      --about "$rtitle in the $TITLE team (Buzz, $project)" >/dev/null
  fi
  echo "identity $role = ${pub[$role]}"
done

# 3. ids file for render_team.sh
ids="$keys_dir/ids"
if ((dry)); then echo "[dry-run] write $ids"; else
  ( umask 077
    { echo "CH=$channel_id"; echo "OWNER_PUB=$owner_pub"
      for role in $ROLES; do echo "${role^^}_PUB=${pub[$role]}"; done; } >"$ids" )
fi

# 4. Relay and per-role secrets
if ((dry)); then echo "[dry-run] write $base/relay.env and secrets/<role>.env"; else
  printf 'BUZZ_RELAY_URL=%s\n' "$relay_ws" >"$base/relay.env"; chmod 640 "$base/relay.env"
  for role in $ROLES; do
    allow=""
    # Claude Code's own identity (assistant session) may address every role.
    if [[ -n "$claude_pub" ]]; then allow="$claude_pub"; fi
    for other in $( . "$roles_dir/$role.role"; echo "${LISTENS_TO:-}" ); do
      [[ -n "${pub[$other]:-}" ]] && allow+="${allow:+,}${pub[$other]}"
    done
    envf="$base/secrets/$role.env"
    # Keep local overrides (AGENT_PROVIDER, AGENT_MODEL, AGENT_EFFORT, ...); rewrite managed keys.
    kept=""
    [[ -f "$envf" ]] && kept="$(grep -vE '^(BUZZ_PRIVATE_KEY|BUZZ_AGENT_OWNER|BUZZ_AGENT_PUBKEY|BUZZ_ACP_RESPOND_TO_ALLOWLIST)=' "$envf" || true)"
    ( umask 037
      { echo "BUZZ_PRIVATE_KEY=${sec[$role]}"
        echo "BUZZ_AGENT_OWNER=$owner_pub"
        echo "BUZZ_AGENT_PUBKEY=${pub[$role]}"
        echo "BUZZ_ACP_RESPOND_TO_ALLOWLIST=${allow:-$owner_pub}"
        [[ -z "$kept" ]] || echo "$kept"; } >"$envf.tmp" )
    chmod 640 "$envf.tmp"; mv -f "$envf.tmp" "$envf"
  done
  if [[ ! -f "$base/secrets/claude.env" && -n "$claude_from" ]]; then
    install -m 640 "/srv/agents/$claude_from/secrets/claude.env" "$base/secrets/claude.env"
    echo "claude.env copied from $claude_from"
  fi
  [[ -f "$base/secrets/claude.env" ]] || echo "NOTE: $base/secrets/claude.env missing (use --claude-from or set_claude_token.sh)"
fi

# 5. Repository mirror, without a remote (the runner never pushes)
for repo_url in "${repo_urls[@]}"; do
  mirror="$base/repos/$(basename "${repo_url%.git}").git"
  if [[ -d "$mirror" ]]; then echo "mirror exists: $mirror"; else
    run git clone -q --mirror "$repo_url" "$mirror"
    ((dry)) || { git -C "$mirror" remote remove origin; chgrp -R "$(id -gn "$RUNNER_USER")" "$mirror"; chmod -R g+rX,g-w "$mirror"; }
  fi
done

# 6. Team protocol
if ((dry)); then echo "[dry-run] render team.md"; else
  IDS_FILE="$ids" "$here/render_team.sh" "$project"
fi

# 7. Buzz project (NIP-MP) linked to the channel
if ((make_project)); then
  if as_owner "$buzz" projects get "$project" >/dev/null 2>&1; then echo "buzz project exists: $project"
  else run as_owner "$buzz" projects create "$project" --name "$TITLE" --description "$description" --channel "$channel_id"; fi
fi

echo "provisioned $project. Next: sudo systemctl start buzz-agent-$project@<role>.service (orch needs a Codex login first)"
