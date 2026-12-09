#!/usr/bin/env bash
# Generic Buzz ACP agent launcher for one project and one role.
# Usage (via systemd buzz-agent-<project>@<role>.service):
#   /opt/buzz-agents/run_agent.sh <project> <role>
#
# Roles are defined by /opt/buzz-agents/roles/<role>.role (provider, model, effort,
# lab access, idle sleep, skills) and enabled per project through ROLES in project.env.
#
# Layout per project (created by install_project.sh):
#   /srv/agents/<project>/project.env   RUNNER_USER, BASE_BRANCH, ROLES, optional SKILLS_<ROLE>, EXTRA_PATH,
#                                       HEARTBEAT_<ROLE> + CHANNEL
#                                        (TEAM_LANGUAGE is read by render_team.sh)
#   /srv/agents/<project>/relay.env     BUZZ_RELAY_URL
#   /srv/agents/<project>/team.md       team protocol (render_team.sh)
#   /srv/agents/<project>/secrets/      <role>.env, claude.env
#   /srv/agents/<project>/repos/        bare mirror (no GitHub remote)
#   /srv/agents/<project>/worktrees/    one Lab clone per role
set -euo pipefail

project="${1:?usage: run_agent.sh <project> <role>}"
role="${2:?usage: run_agent.sh <project> <role>}"
[[ "$project" =~ ^[a-z0-9-]+$ ]] || { echo "invalid project" >&2; exit 2; }
[[ "$role" =~ ^[a-z]+$ ]] || { echo "invalid role" >&2; exit 2; }

runtime=/opt/buzz-agents
base="/srv/agents/$project"
# shellcheck source=/dev/null
. "$base/project.env"
ROLES="${ROLES:-orch dev audit}"

[[ -f "$runtime/roles/$role.role" ]] || { echo "unknown role: $role" >&2; exit 2; }
# Exit 0 (not restarted by systemd) when the role is not enabled or not provisioned yet.
[[ " $ROLES " == *" $role "* ]] || { echo "role $role is not enabled for $project; nothing to do" >&2; exit 0; }
[[ -r "$base/secrets/$role.env" && -r "$base/team.md" ]] \
  || { echo "role $role of $project is not provisioned yet (secrets/team.md missing); nothing to do" >&2; exit 0; }
# shellcheck source=/dev/null
. "$runtime/roles/$role.role"
PROVIDER="${PROVIDER:-claude}"; MODEL="${MODEL:-}"; EFFORT="${EFFORT:-}"
LAB_ACCESS="${LAB_ACCESS:-ro}"; SKILLS="${SKILLS:-}"; SLEEP_AFTER="${SLEEP_AFTER:-0}"

[[ "$(id -un)" == "$RUNNER_USER" ]] || { echo "must run as $RUNNER_USER" >&2; exit 1; }
if [[ -e /home/owner ]]; then
  echo "STOP: /home is visible; run through systemd (ProtectHome=yes)" >&2
  exit 1
fi

export HOME
HOME="$(getent passwd "$RUNNER_USER" | cut -d: -f6)"
export PATH="$runtime/node/bin:$runtime/acp/node_modules/.bin:$runtime/bin:/usr/local/bin:/usr/bin:/bin"
# Project tools (a pinned SDK, PostgreSQL binaries, ...): EXTRA_PATH in project.env, absolute
# directories only. Appended, so a project directory can never shadow the runtime's own binaries.
if [[ -n "${EXTRA_PATH:-}" ]]; then
  [[ "$EXTRA_PATH" =~ ^/[A-Za-z0-9._/-]+(:/[A-Za-z0-9._/-]+)*$ ]] || { echo "invalid EXTRA_PATH" >&2; exit 2; }
  PATH="$PATH:$EXTRA_PATH"
fi
umask 007

# Role defaults; secrets/<role>.env may override AGENT_PROVIDER (claude|codex),
# AGENT_MODEL and AGENT_EFFORT (Claude roles only).
default_provider="$PROVIDER"
default_model="$MODEL"
default_effort="$EFFORT"

set -a
# shellcheck source=/dev/null
. "$base/relay.env"
# shellcheck source=/dev/null
. "$base/secrets/$role.env"
AGENT_PROVIDER="${AGENT_PROVIDER:-$default_provider}"
case "$AGENT_PROVIDER" in
  claude) agent_command=claude-agent-acp ;;
  codex)  agent_command=codex-acp ;;
  *) echo "invalid AGENT_PROVIDER: $AGENT_PROVIDER" >&2; exit 2 ;;
esac
if [[ "$agent_command" == "claude-agent-acp" ]]; then
  # shellcheck source=/dev/null
  . "$base/secrets/claude.env"
  ANTHROPIC_MODEL="${AGENT_MODEL:-$default_model}"
  CLAUDE_CODE_EFFORT_LEVEL="${AGENT_EFFORT:-$default_effort}"
else
  CODEX_HOME="$HOME/codex-$role"
  INITIAL_AGENT_MODE=agent
  NO_BROWSER=1
fi
set +a

lab="$base/worktrees/lab-$role"
mapfile -t mirrors < <(find "$base/repos" -mindepth 1 -maxdepth 1 -name '*.git' | sort)
[[ ${#mirrors[@]} -gt 0 ]] || { echo "no mirror in $base/repos" >&2; exit 1; }
# Mirrors are owned by owner (who refreshes them); the runner only reads them.
# shellcheck source=/dev/null
. "$runtime/lab_sync.sh"
trust_mirrors
# One mirror: the Lab is the clone itself. Several mirrors: the Lab is a plain directory
# holding one clone per repository (lab-<role>/<repo>), each on its own agents/ branch.
if [[ ${#mirrors[@]} -eq 1 ]]; then
  if [[ ! -f "$lab/.git/HEAD" ]]; then
    git clone -q --branch "$BASE_BRANCH" "${mirrors[0]}" "$lab"
    git -C "$lab" checkout -q -b "agents/$project-lab-$role"
  fi
else
  mkdir -p "$lab"
  for mirror in "${mirrors[@]}"; do
    name="$(basename "$mirror" .git)"
    if [[ ! -d "$lab/$name/.git" ]]; then
      git clone -q --branch "$BASE_BRANCH" "$mirror" "$lab/$name"
      git -C "$lab/$name" checkout -q -b "agents/$project-lab-$role"
    fi
  done
fi

# A previous start may have locked the Lab (read-only roles); unlock it for setup.
# .git is never locked; files owned by someone else (e.g. an index touched by the owner) are skipped.
find "$lab" -path '*/.git' -prune -o -exec chmod u+w {} + 2>/dev/null || true

# Bring the Lab up to date with its mirror (rules in lab_sync.sh; the periodic sync_labs.sh timer uses the
# same code). Held under the same lock as the timer so the two never run together.
# shellcheck source=/dev/null
. "$runtime/lab_sync.sh"
exec 8>"$base/logs/.labsync-$role.lock"
flock -w 60 8 || echo "[run_agent] warning: lab sync lock busy; continuing" >&2
sync_lab_dir "$lab"
flock -u 8 2>/dev/null || true

# Skills: role defaults plus project extras (SKILLS_<ROLE> in project.env).
# Claude roles read project skills from <lab>/.claude/skills.
if [[ "$AGENT_PROVIDER" == "claude" ]]; then
  extra_var="SKILLS_${role^^}"
  mkdir -p "$lab/.claude/skills"
  for skill in $SKILLS ${!extra_var:-}; do
    src="$runtime/skills/$skill"
    if [[ -d "$src" ]]; then
      rm -rf "$lab/.claude/skills/$skill"
      cp -r "$src" "$lab/.claude/skills/$skill"
    else
      echo "[run_agent] warning: skill $skill not installed" >&2
    fi
  done
  # Soft guard for read-only roles: Claude Code project settings deny file edits and
  # history-changing git commands. systemd still limits writes to the project directory.
  if [[ "$LAB_ACCESS" == "ro" ]]; then
    cat >"$lab/.claude/settings.local.json" <<'JSON'
{
  "permissions": {
    "deny": ["Edit", "Write", "NotebookEdit", "Bash(git commit:*)", "Bash(git push:*)", "Bash(git reset:*)", "Bash(git checkout -b:*)"]
  }
}
JSON
  else
    rm -f "$lab/.claude/settings.local.json"
  fi
  # Keep tooling files out of a single-repo Lab's git status.
  if [[ -f "$lab/.git/HEAD" ]]; then
    exclude="$lab/.git/info/exclude"
    mkdir -p "$lab/.git/info"
    grep -qxF '.claude/' "$exclude" 2>/dev/null || echo '.claude/' >>"$exclude"
  fi
fi
# Read-only roles: working-tree files and directories lose their write bit; .git stays
# writable so git status keeps working. This prevents accidental edits by the agent in its
# own private Lab (not the owner's repositories, not production); it is not a sandbox.
if [[ "$LAB_ACCESS" == "ro" ]]; then
  find "$lab" -path '*/.git' -prune -o -exec chmod a-w {} + 2>/dev/null || true
fi
cd "$lab"

export BUZZ_RELAY_URL="${BUZZ_RELAY_URL:?missing in relay.env}"
export BUZZ_ACP_AGENT_COMMAND="$agent_command"

# Roles with SLEEP_AFTER > 0 stay subscribed but release their worker processes when
# idle; the next accepted event wakes them.
sleep_args=()
if [[ "${SLEEP_AFTER:-0}" -gt 0 ]]; then
  sleep_args=(--lazy-pool --idle-pool-sleep "$SLEEP_AFTER")
fi
# Follow-up without a mention. Headless buzz-acp does not run Buzz Attention (timers, event watches), but it can
# wake the agent on a timer: HEARTBEAT_<ROLE>=<seconds> in project.env, with the prompt roles/<role>.heartbeat.md
# and CHANNEL=<uuid> (the project channel) substituted for {{CHANNEL}}. buzz-acp skips a heartbeat while the role
# is busy or its pool sleeps, so it is refused for roles with SLEEP_AFTER > 0. Off by default.
min_heartbeat=600
heartbeat_var="HEARTBEAT_${role^^}"
heartbeat="${!heartbeat_var:-0}"
heartbeat_file="$runtime/roles/$role.heartbeat.md"
heartbeat_args=()
if [[ "$heartbeat" != 0 ]]; then
  if [[ ! "$heartbeat" =~ ^[0-9]+$ ]] || ((10#$heartbeat < min_heartbeat)); then
    echo "[run_agent] warning: $heartbeat_var must be 0 or >= $min_heartbeat seconds; heartbeat off" >&2
  elif [[ ! "${CHANNEL:-}" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
    echo "[run_agent] warning: $heartbeat_var needs CHANNEL=<uuid> in project.env; heartbeat off" >&2
  elif [[ ! -r "$heartbeat_file" ]]; then
    echo "[run_agent] warning: $heartbeat_file missing; heartbeat off" >&2
  elif [[ "${SLEEP_AFTER:-0}" -gt 0 ]]; then
    echo "[run_agent] warning: role $role sleeps when idle (SLEEP_AFTER); heartbeat off" >&2
  else
    heartbeat_args=(--heartbeat-interval "$((10#$heartbeat))" --heartbeat-prompt "$(sed "s/{{CHANNEL}}/$CHANNEL/g" "$heartbeat_file")")
  fi
fi
echo "[run_agent] project=$project role=$role provider=$AGENT_PROVIDER model=${ANTHROPIC_MODEL:-n/a} effort=${CLAUDE_CODE_EFFORT_LEVEL:-n/a} lab=$LAB_ACCESS sleep=${SLEEP_AFTER:-0} heartbeat=${heartbeat_args[1]:-0}" >&2

exec buzz-acp \
  --agent-owner "$BUZZ_AGENT_OWNER" \
  --respond-to allowlist \
  --respond-to-allowlist "$BUZZ_ACP_RESPOND_TO_ALLOWLIST" \
  --team-instructions "$(cat "$base/team.md")" \
  --idle-timeout 620 \
  --max-turn-duration 1800 \
  "${sleep_args[@]}" "${heartbeat_args[@]}"
