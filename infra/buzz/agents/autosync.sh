#!/usr/bin/env bash
# Owner-side, run every minute by cron (see enable_autosync.sh): keep each project's mirrors current with the
# owner's repositories and the buzz/<role> branches current with the agents' Labs.
# Usage: autosync.sh <project>...      Silent unless something changed or failed; output goes to ~/buzz-home/autosync.log
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
log="${AUTOSYNC_LOG:-$HOME/buzz-home/autosync.log}"
mkdir -p "$(dirname "$log")"
exec 9>"${TMPDIR:-/tmp}/buzz-autosync-$(id -un).lock"
flock -n 9 || exit 0
for project in "$@"; do
  {
    "$here/refresh_mirrors.sh" "$project" --quiet
    "$here/import_lab.sh" "$project" --auto
  } 2>&1 | sed "s/^/[$(date -u +%FT%TZ)] $project: /" >>"$log"
done
# Keep the log small.
if [[ -f "$log" && $(stat -c %s "$log") -gt 1048576 ]]; then
  tail -n 2000 "$log" >"$log.tmp" && mv -f "$log.tmp" "$log"
fi
exit 0
