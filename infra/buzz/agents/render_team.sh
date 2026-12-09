#!/usr/bin/env bash
# Render /srv/agents/<project>/team.md from the roles enabled in project.env.
# Usage: render_team.sh <project> [out-file]
# Env:   ROLES_DIR   role library (default: ../roles next to this script)
#        BASE        project directory (default: /srv/agents/<project>)
#        IDS_FILE    pubkeys file (default: ~/buzz-home/projects/<project>/ids)
# Run as the owner; it never prints private keys.
set -euo pipefail

project="${1:?usage: render_team.sh <project> [out-file]}"
[[ "$project" =~ ^[a-z0-9-]+$ ]] || { echo "invalid project" >&2; exit 2; }
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
roles_dir="${ROLES_DIR:-$here/../roles}"
base="${BASE:-/srv/agents/$project}"
ids_file="${IDS_FILE:-$HOME/buzz-home/projects/$project/ids}"
out="${2:-$base/team.md}"

# shellcheck source=/dev/null
. "$base/project.env"
# shellcheck source=/dev/null
. "$ids_file"
ROLES="${ROLES:-orch dev audit}"
CODE="${CODE:-$project}"
TITLE="${TITLE:-$project}"
# Conversation language of the team (TEAM_LANGUAGE in project.env); code stays in English.
TEAM_LANGUAGE="${TEAM_LANGUAGE:-English}"
[[ "$TEAM_LANGUAGE" =~ ^[A-Za-z][A-Za-z\ -]{1,30}$ ]] || { echo "invalid TEAM_LANGUAGE: use a language name" >&2; exit 2; }

# Owner pubkey: ids file first, otherwise from the first role's secrets (value not printed).
owner_pub="${OWNER_PUB:-}"
if [[ -z "$owner_pub" ]]; then
  first="${ROLES%% *}"
  owner_pub="$(sed -n 's/^BUZZ_AGENT_OWNER=//p' "$base/secrets/$first.env" | head -n 1)"
fi
[[ "$owner_pub" =~ ^[0-9a-f]{64}$ ]] || { echo "owner pubkey missing" >&2; exit 1; }

# Order roles by ORDER from their .role files.
ordered=()
while IFS= read -r line; do ordered+=("${line#* }"); done < <(
  for r in $ROLES; do
    ( . "$roles_dir/$r.role"; echo "$ORDER $r" )
  done | sort -n
)

pub_of() { local v="${1^^}_PUB"; echo "${!v:?missing $v in $ids_file}"; }

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
{
  echo "# $TITLE team in Buzz"
  echo
  echo "| Role (and display name) | Pubkey |"
  echo "|---|---|"
  echo "| Owner (human, decides) | $owner_pub |"
  for r in "${ordered[@]}"; do
    pk="$(pub_of "$r")" || exit 1
    ( . "$roles_dir/$r.role"; echo "| $ROLE_TITLE | $pk |" )
  done
  echo
  echo "Labs (in $base/worktrees, branch \`agents/$project-lab-<role>\`):"
  for r in "${ordered[@]}"; do
    ( . "$roles_dir/$r.role"; echo "- $ROLE_TITLE: \`$base/worktrees/lab-$r\` ($LAB_ACCESS), outbox \`$base/outbox/$r\`" )
  done
  echo
  echo "Base branch: \`$BASE_BRANCH\`. The project instructions (\`CLAUDE.md\`, \`AGENTS.md\`,"
  echo "\`Claude.md\`) in the Lab take precedence for code conventions."
  echo
  echo "Conversation language: **$TEAM_LANGUAGE**. Write every message to the Owner and to the other roles,"
  echo "including plans, reports and questions, in $TEAM_LANGUAGE. Code, commands, file names, commit"
  echo "messages and code comments stay in English. The Owner approves with a message starting with \"Approved\" or its"
  echo "equivalent in $TEAM_LANGUAGE (a word listed in GATE_APPROVAL_WORDS in project.env)."
  echo
  cat "$roles_dir/team-header.md"
  echo
  echo "## Roles"
  for r in "${ordered[@]}"; do
    echo
    cat "$roles_dir/$r.md"
  done
} >"$tmp"

install -m 0640 "$tmp" "$out"
echo "rendered $out (roles: ${ordered[*]})"
