#!/usr/bin/env bash
# Shows at a glance what the agents of a project are doing right now (the Buzz UI does not).
# Usage: buzz_activity.sh <project> [--watch [seconds]]
#   per role: service state, CPU of the role's processes, age of its last log write, and the work
#   processes it is running (tests, installs, builds), found through the role's systemd cgroup.
# Read-only: no secrets, no log contents and no messages are read; only process lists and file times.
# Run as the owner; needs no sudo.
set -uo pipefail

usage() { echo "usage: buzz_activity.sh <project> [--watch [seconds]]" >&2; exit 2; }
project="${1:-}"; [[ "$project" =~ ^[a-z0-9-]+$ ]] || usage
shift
watch=0; interval=5
if [[ "${1:-}" == "--watch" ]]; then
  watch=1
  if [[ -n "${2:-}" ]]; then [[ "$2" =~ ^[0-9]+$ && "$2" -ge 2 ]] || usage; interval="$2"; fi
fi

base="/srv/agents/$project"
[[ -r "$base/project.env" ]] || { echo "unknown project: $project" >&2; exit 2; }
# shellcheck source=/dev/null
. "$base/project.env"
ROLES="${ROLES:-orch dev audit}"

# Agent plumbing that is always running; everything else in a role's cgroup is work.
infra='buzz-acp|claude-agent-acp|codex-acp|run_agent\.sh|claude-agent-sdk|codex\.js|/bin/codex|^codex( |$)|shell-snapshots|^sleep |^time '

cg_dir() { local cg; cg="$(systemctl show -p ControlGroup --value "buzz-agent-$project@$1.service" 2>/dev/null)"; [[ -n "$cg" ]] && echo "/sys/fs/cgroup$cg"; }
cpu_usec() { awk '/^usage_usec/ {print $2}' "$1/cpu.stat" 2>/dev/null || echo 0; }
fmt_age() { local s="$1"; if ((s < 90)); then echo "${s}s"; elif ((s < 5400)); then echo "$((s / 60))m"; else echo "$((s / 3600))h$((s % 3600 / 60))m"; fi; }

render() {
  declare -A dir start
  local role d now
  for role in $ROLES; do
    d="$(cg_dir "$role")"
    [[ -n "$d" && -r "$d/cpu.stat" ]] && { dir[$role]="$d"; start[$role]="$(cpu_usec "$d")"; }
  done
  sleep 1
  now="$(date +%s)"
  printf '%s  %s  (UTC %s)\n\n' "$project" "Buzz agents" "$(date -u +%H:%M:%S)"
  printf '%-10s %-12s %5s  %-12s %s\n' ROLE STATE CPU "LOG AGE" "WORK PROCESSES"
  for role in $ROLES; do
    local state log age cpu="-" lines work=0 first=1 pid line
    state="$(systemctl is-active "buzz-agent-$project@$role.service" 2>/dev/null)"
    log="$base/logs/$role.log"
    age="-"; [[ -e "$log" ]] && age="$(fmt_age $((now - $(stat -c %Y "$log"))))"
    lines=""
    if [[ -n "${dir[$role]:-}" ]]; then
      cpu="$(( ($(cpu_usec "${dir[$role]}") - ${start[$role]}) / 10000 ))%"
      while read -r pid; do
        line="$(ps -o etimes=,pcpu=,args= -p "$pid" 2>/dev/null | cut -c1-130)"
        [[ -n "$line" ]] || continue
        read -r _ _ cmd <<<"$line"
        grep -Eq "$infra" <<<"$cmd" && continue
        lines+="$line"$'\n'
      done < <(cat "${dir[$role]}/cgroup.procs" 2>/dev/null)
      [[ -n "$lines" ]] && work=1
    fi
    local label="idle"
    [[ "$state" != "active" ]] && label="STOPPED ($state)"
    ((work)) && label="WORKING"
    if ((work)); then
      while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        local secs pc cmd
        read -r secs pc cmd <<<"$line"
        if ((first)); then printf '%-10s %-12s %5s  %-12s ' "$role" "$label" "$cpu" "$age"; first=0
        else printf '%-10s %-12s %5s  %-12s ' "" "" "" ""; fi
        printf '%-6s %5s%%  %s\n' "$(fmt_age "$secs")" "$pc" "$cmd"
      done <<<"$lines"
    else
      printf '%-10s %-12s %5s  %-12s -\n' "$role" "$label" "$cpu" "$age"
    fi
  done
  printf '\nLOG AGE = last write to the role log; a role running a long command writes neither to the log nor to the channel.\n'
}

if ((watch)); then
  while true; do out="$(render)"; printf '\033[H\033[2J%s\n(Ctrl+C exits; refresh every %ss)\n' "$out" "$interval"; sleep "$interval"; done
else
  render
fi
