#!/usr/bin/env bash
# Refresh a project's repository mirrors from the owner's working clones (or a URL).
# Usage: refresh_mirrors.sh <project> [--from <repo>=<path-or-url>]... [--dry-run] [--force] [--restart] [--quiet]
#
# Why: the agents work on a snapshot. Mirrors in /srv/agents/<project>/repos have no remote,
# so they never update by themselves, and the owner's newest commits are often not on GitHub
# yet. autosync.sh runs this every minute; run it by hand (dry run first) to see how far behind they are.
#
# Source of each mirror, first match wins:
#   --from <repo>=<path-or-url>          (<repo> is the mirror name without .git)
#   REPO_SRC_<REPO>=<path-or-url>        in /srv/agents/<project>/project.env
#                                        (REPO upper-cased, non-alphanumerics -> _)
# Only committed work on BASE_BRANCH is copied; uncommitted changes and other branches are not.
# A diverged update (the source branch does not contain the mirror's commit) is refused unless --force.
#
# Labs follow their mirror by themselves (sync_labs.sh timer, or at agent start; fast-forward only).
# --restart restarts the project's units after a change; that interrupts any task in progress.
# --quiet prints only what changed or failed. Run as the owner. Nothing is pushed anywhere;
# no secrets are read or printed.
set -euo pipefail
umask 022

usage() { echo "usage: refresh_mirrors.sh <project> [--from repo=path-or-url]... [--dry-run] [--force] [--restart] [--quiet]" >&2; exit 2; }
project="${1:-}"; [[ -n "$project" ]] || usage
shift
[[ "$project" =~ ^[a-z0-9-]+$ ]] || { echo "invalid project" >&2; exit 2; }

declare -A from=()
dry=0; force=0; restart=0; quiet=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --from)
      [[ "${2:-}" == *=* ]] || usage
      from["${2%%=*}"]="${2#*=}"; shift 2 ;;
    --dry-run) dry=1; shift ;;
    --force) force=1; shift ;;
    --restart) restart=1; shift ;;
    --quiet) quiet=1; shift ;;
    *) usage ;;
  esac
done

base="${BASE:-/srv/agents/$project}"
[[ -r "$base/project.env" ]] || { echo "unknown project: $project" >&2; exit 2; }
# shellcheck source=/dev/null
. "$base/project.env"
BASE_BRANCH="${BASE_BRANCH:-main}"
ROLES="${ROLES:-orch dev audit}"

mapfile -t mirrors < <(find "$base/repos" -mindepth 1 -maxdepth 1 -name '*.git' | sort)
[[ ${#mirrors[@]} -gt 0 ]] || { echo "no mirror in $base/repos" >&2; exit 1; }

source_for() { # $1 = repo name; prints the configured source or nothing
  local name="$1" key
  key="REPO_SRC_$(echo "$name" | tr '[:lower:]' '[:upper:]' | tr -c 'A-Z0-9\n' '_')"
  if [[ -n "${from[$name]:-}" ]]; then echo "${from[$name]}"; else echo "${!key:-}"; fi
}

is_local() { [[ -d "$1/.git" || -f "$1/HEAD" ]]; }

changed=0; failed=0; uneventful=0

# Prints a report for one mirror (stdout/stderr are captured by the caller); updates changed/failed/uneventful.
refresh_one() {
  local mirror="$1" name src old new fast_forward upstream unpublished
  name="$(basename "$mirror" .git)"
  src="$(source_for "$name")"
  echo "== $name"
  if [[ -z "$src" ]]; then
    echo "   no source: pass --from $name=<path-or-url> or set REPO_SRC_* in $base/project.env" >&2
    failed=1; return 0
  fi

  old="$(git --git-dir="$mirror" rev-parse -q --verify "refs/heads/$BASE_BRANCH" || true)"
  if is_local "$src"; then
    new="$(git -C "$src" rev-parse -q --verify "refs/heads/$BASE_BRANCH" || true)"
  else
    new="$(git ls-remote "$src" "refs/heads/$BASE_BRANCH" | cut -f1)"
  fi
  if [[ -z "$new" ]]; then
    echo "   source has no branch $BASE_BRANCH: $src" >&2; failed=1; return 0
  fi
  if [[ "$old" == "$new" ]]; then
    echo "   up to date at ${new:0:7} (source: $src)"; uneventful=1; return 0
  fi

  echo "   source: $src"
  echo "   mirror ${old:0:7} -> source ${new:0:7}"
  fast_forward=1
  if is_local "$src"; then
    if [[ -n "$old" ]] && git -C "$src" cat-file -e "$old^{commit}" 2>/dev/null; then
      git -C "$src" merge-base --is-ancestor "$old" "$new" || fast_forward=0
      echo "   new commits: $(git -C "$src" rev-list --count "$old..$new")"
      git -C "$src" log --oneline -n 8 "$old..$new" | sed 's/^/     /'
    fi
    if upstream="$(git -C "$src" rev-parse -q --verify "refs/remotes/origin/$BASE_BRANCH")"; then
      unpublished="$(git -C "$src" rev-list --count "$upstream..$new")"
      ((unpublished == 0)) || echo "   NOTE: $unpublished commits are not on GitHub yet (agents will see them)"
    fi
    if [[ "$(git -C "$src" branch --show-current)" == "$BASE_BRANCH" ]] \
       && [[ -n "$(git -C "$src" status --porcelain --untracked-files=no)" ]]; then
      echo "   NOTE: uncommitted changes in $src are not included"
    fi
  fi
  if ((fast_forward == 0 && force == 0)); then
    echo "   REFUSED: diverged (the source $BASE_BRANCH does not contain the mirror commit ${old:0:7}); use another source such as the GitHub URL, or --force to overwrite" >&2
    failed=1; return 0
  fi
  if ((dry)); then echo "   [dry-run] would update $BASE_BRANCH"; changed=1; return 0; fi

  git --git-dir="$mirror" fetch -q --no-tags "$src" "+refs/heads/$BASE_BRANCH:refs/heads/$BASE_BRANCH"
  # The runner only reads mirrors; keep them group-readable and not group-writable.
  chgrp -R "$(id -gn "$RUNNER_USER")" "$mirror" 2>/dev/null || true
  chmod -R g+rX,g-w "$mirror"
  echo "   updated to ${new:0:7}"
  changed=1
}

for mirror in "${mirrors[@]}"; do
  report="$(mktemp)"; uneventful=0
  refresh_one "$mirror" >"$report" 2>&1 || true
  if ! ((quiet && uneventful)); then cat "$report"; fi
  rm -f "$report"
done

((failed == 0)) || { echo "some mirrors were not refreshed (see above)" >&2; }
if ((dry)); then ((quiet && ! changed)) || echo "dry run: nothing changed"; exit $((failed ? 1 : 0)); fi

if ((changed)); then
  if ((restart)); then
    for role in $ROLES; do
      sudo -n systemctl restart "buzz-agent-$project@$role.service" && echo "restarted $role" || echo "could not restart $role" >&2
    done
  elif ! ((quiet)); then
    echo "Labs follow their mirror within a minute (sync_labs timer) or at the next agent start."
  fi
fi
exit $((failed ? 1 : 0))
