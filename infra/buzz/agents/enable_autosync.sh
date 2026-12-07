#!/usr/bin/env bash
# Install (or remove) the owner's cron entry that runs autosync.sh every minute for the given projects.
# Usage: enable_autosync.sh <project>...     |     enable_autosync.sh --disable
# Needs the runtime installed first (install_project.sh copies autosync.sh to /opt/buzz-agents).
set -euo pipefail
tool=/opt/buzz-agents/autosync.sh
tag="# buzz-autosync"
current="$(crontab -l 2>/dev/null | grep -vF "$tag" || true)"
if [[ "${1:-}" == "--disable" ]]; then
  printf '%s\n' "$current" | crontab -
  echo "autosync removed from your crontab"; exit 0
fi
[[ $# -gt 0 ]] || { echo "usage: enable_autosync.sh <project>... | --disable" >&2; exit 2; }
[[ -x "$tool" ]] || { echo "missing $tool: run install_project.sh first" >&2; exit 1; }
for project in "$@"; do [[ "$project" =~ ^[a-z0-9-]+$ ]] || { echo "invalid project: $project" >&2; exit 2; }; done
printf '%s\n* * * * * %s %s %s\n' "$current" "$tool" "$*" "$tag" | sed '/^$/d' | crontab -
echo "cron entry installed: every minute, projects: $*"
crontab -l | grep -F "$tag"
