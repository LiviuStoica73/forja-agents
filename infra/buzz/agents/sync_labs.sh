#!/usr/bin/env bash
# Runner-side periodic sync of every Lab of a project with its mirror (fast-forward rules in lab_sync.sh).
# Usage: /opt/buzz-agents/sync_labs.sh <project>      (run by buzz-labsync-<project>.timer as the runner)
# Cheap when nothing changed: one fetch per clone from the local mirror, no permission changes.
set -euo pipefail

project="${1:?usage: sync_labs.sh <project>}"
[[ "$project" =~ ^[a-z0-9-]+$ ]] || { echo "invalid project" >&2; exit 2; }
runtime=/opt/buzz-agents
base="/srv/agents/$project"
# shellcheck source=/dev/null
. "$base/project.env"
BASE_BRANCH="${BASE_BRANCH:-main}"
ROLES="${ROLES:-orch dev audit}"
[[ "$(id -un)" == "$RUNNER_USER" ]] || { echo "must run as $RUNNER_USER" >&2; exit 1; }
export HOME
HOME="$(getent passwd "$RUNNER_USER" | cut -d: -f6)"
umask 007

mapfile -t mirrors < <(find "$base/repos" -mindepth 1 -maxdepth 1 -name '*.git' | sort)
[[ ${#mirrors[@]} -gt 0 ]] || exit 0
# shellcheck source=/dev/null
. "$runtime/lab_sync.sh"
trust_mirrors
export LABSYNC_STATE="$base/logs/.labsync-state"

for role in $ROLES; do
  [[ -f "$runtime/roles/$role.role" ]] || continue
  lab="$base/worktrees/lab-$role"
  [[ -d "$lab" ]] || continue
  access="$( . "$runtime/roles/$role.role"; echo "${LAB_ACCESS:-ro}" )"

  # Never run at the same time as the agent's own start-up sync.
  exec 9>"$base/logs/.labsync-$role.lock"
  flock -n 9 || { exec 9>&-; continue; }

  behind=0
  while IFS= read -r clone; do
    [[ -n "$clone" ]] && clone_is_behind "$clone" && behind=1
  done < <(lab_clones "$lab")

  if ((behind)); then
    # Read-only Labs are write-locked; open them only for the update, then lock again.
    [[ "$access" == "ro" ]] && find "$lab" -path '*/.git' -prune -o -exec chmod u+w {} + 2>/dev/null || true
    sync_lab_dir "$lab"
    [[ "$access" == "ro" ]] && find "$lab" -path '*/.git' -prune -o -exec chmod a-w {} + 2>/dev/null || true
  fi
  exec 9>&-
done
exit 0
