#!/usr/bin/env bash
# Hand a finished Buzz task over to the project: bring the writing roles' Lab branches into the
# owner's working repositories as local branches and print the prompt for the project's own Claude Code.
# Usage: import_lab.sh <project> <task-id> [--roles "dev ux"] [--template FILE] [--skip-gate "<reason>"]
#        import_lab.sh <project> --auto [--roles "dev ux"]     (quiet; used by autosync.sh)
#
# What it does (nothing leaves this computer; no merge, no checkout, no push):
#   - for every repo of the project and every writing role (LAB_ACCESS=rw), fetches the role's Lab branch
#     into the repo named in REPO_SRC_<REPO> (project.env) as branch  buzz/<task-id>/<role>
#   - reports per branch: base, head, commits ahead of the source's BASE_BRANCH, whether it fast-forwards,
#     and how many commits of the source's BASE_BRANCH are not on origin yet (they get published by a push)
#   - fills the project hand-over prompt (templates/PROMPT_TASK_HANDOVER.md) with that table and prints it
#   - copies the reports the read-only roles left in /srv/agents/<project>/outbox/<role>/<task-id>/ to
#     ~/buzz-handover/<project>/<task-id>/ (HANDOVER_ROOT), so they outlive the task
#   - handover gate (handover_gate.py): reads the task thread in Buzz and refuses the hand-over (removes the
#     branches it just created, exit 3) unless the Owner approved the current `PLAN <task>` before the first
#     delivered commit and every reviewer the plan names signed `VERDICT <task> <sha> <passing verdict>` on the
#     exact head (later commits only inside docs/ai-tasks/<task>/). Pubkeys and channel: IDS_FILE (default
#     ~/buzz-home/projects/<project>/ids); approvers: GATE_APPROVERS in project.env (default "owner"), approval
#     words: GATE_APPROVAL_WORDS (default "approved"; add the word your team language uses);
#     the thread is read with BUZZ_READER (default ~/bin/buzz-claude, a read-only identity, never the Owner's).
#     --skip-gate "<reason>" bypasses it; the reason is written into the prompt. --auto is not gated: its
#     buzz/<role> branches are for viewing only and must not be integrated.
# A repo without a local clone in REPO_SRC_* (URL or unset; the project is developed on another computer, e.g. ProjD)
# is imported into a bare repository ~/buzz-import/<project>/<repo>.git (IMPORT_ROOT), kept at the mirror's BASE_BRANCH;
# the prompt then tells the other computer how to `git fetch` the branches (HANDOVER_SSH_HOST overrides the host name).
# --auto keeps one branch per role, buzz/<role>, at the Lab's head (no prompt, silent unless something changed),
# so the owner's repositories always show the agents' latest work.
# Diagnostics go to stderr, the prompt to stdout:  import_lab.sh projc PC-21 > /tmp/prompt.md
# Run as the owner. Re-running is safe (the branches are moved to the Labs' current heads).
set -euo pipefail

usage() { echo "usage: import_lab.sh <project> <task-id>|--auto [--roles \"dev ux\"] [--template FILE] [--skip-gate \"<reason>\"]" >&2; exit 2; }
project="${1:-}"; task="${2:-}"
[[ -n "$project" && -n "$task" ]] || usage
shift 2
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Works from the repository (agents/ next to roles/ and templates/) and from /opt/buzz-agents (flat layout).
if [[ -d "$here/roles" ]]; then root="$here"; else root="$here/.."; fi
roles_dir="${ROLES_DIR:-$root/roles}"
template="$root/templates/PROMPT_TASK_HANDOVER.md"
auto=0; [[ "$task" == "--auto" ]] && auto=1
only_roles=""; skip_gate=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --roles) only_roles="${2:?}"; shift 2 ;;
    --template) template="${2:?}"; shift 2 ;;
    --skip-gate) skip_gate="${2:?}"; shift 2 ;;
    *) usage ;;
  esac
done
[[ "$project" =~ ^[a-z0-9-]+$ && ( "$task" == "--auto" || "$task" =~ ^[A-Za-z0-9._-]+$ ) ]] || { echo "invalid project or task" >&2; exit 2; }

base="${BASE:-/srv/agents/$project}"
[[ -r "$base/project.env" ]] || { echo "unknown project: $project" >&2; exit 2; }
# shellcheck source=/dev/null
. "$base/project.env"
BASE_BRANCH="${BASE_BRANCH:-main}"
ROLES="${ROLES:-orch dev audit}"

mapfile -t mirrors < <(find "$base/repos" -mindepth 1 -maxdepth 1 -name '*.git' | sort)
[[ ${#mirrors[@]} -gt 0 ]] || { echo "no mirror in $base/repos" >&2; exit 1; }

writers=()
for role in ${only_roles:-$ROLES}; do
  if ( . "$roles_dir/$role.role"; [[ "${LAB_ACCESS:-ro}" == "rw" ]] ); then writers+=("$role"); fi
done
[[ ${#writers[@]} -gt 0 ]] || { echo "no writing role among: ${only_roles:-$ROLES}" >&2; exit 1; }

src_for() {
  local key="REPO_SRC_$(echo "$1" | tr '[:lower:]' '[:upper:]' | tr -c 'A-Z0-9\n' '_')"
  echo "${!key:-}"
}

# The owner's repository is not a local clone here (REPO_SRC_* is a URL or unset, e.g. the project is developed on
# another computer): hand over through a bare repository on this machine, kept at the mirror's BASE_BRANCH.
import_root="${IMPORT_ROOT:-$HOME/buzz-import}"
import_repo() {
  local name="$1" mirror="$2" repo="$import_root/$project/$1.git" want have
  if [[ ! -d "$repo" ]]; then
    mkdir -p "$import_root/$project"
    git clone -q --bare --no-tags "$mirror" "$repo" || { echo "cannot create $repo" >&2; return 1; }
  fi
  want="$(git --git-dir="$mirror" rev-parse -q --verify "refs/heads/$BASE_BRANCH" || true)"
  have="$(git --git-dir="$repo" rev-parse -q --verify "refs/heads/$BASE_BRANCH" || true)"
  if [[ -n "$want" && "$want" != "$have" ]]; then
    git --git-dir="$repo" fetch -q --no-tags "$mirror" "+refs/heads/$BASE_BRANCH:refs/heads/$BASE_BRANCH" || return 1
  fi
  echo "$repo"
}

rows=""; notes=""; imported=0; remote_repos=(); gate_heads=(); gate_bases=()
for mirror in "${mirrors[@]}"; do
  name="$(basename "$mirror" .git)"
  # The Lab starts from the mirror's BASE_BRANCH, which can be ahead of the owner's local one: not task work.
  mirror_base="$(git --git-dir="$mirror" rev-parse -q --verify "refs/heads/$BASE_BRANCH" || true)"
  [[ -n "$mirror_base" ]] && gate_bases+=(--also-base "$mirror_base")
  src="$(src_for "$name")"
  if [[ -z "$src" || ! -d "$src/.git" ]]; then
    src="$(import_repo "$name" "$mirror")" || continue
    remote_repos+=("$name|$src")
  fi
  for role in "${writers[@]}"; do
    if [[ ${#mirrors[@]} -eq 1 ]]; then lab="$base/worktrees/lab-$role"; else lab="$base/worktrees/lab-$role/$name"; fi
    branch="agents/$project-lab-$role"
    git -c safe.directory="$lab" -C "$lab" rev-parse -q --verify "refs/heads/$branch" >/dev/null 2>&1 || continue
    if ((auto)); then ref="buzz/$role"; else ref="buzz/$task/$role"; fi
    if ((auto)); then
      # Cheap no-op: the branch already points at the Lab's head.
      labhead="$(git -c safe.directory="$lab" -C "$lab" rev-parse "refs/heads/$branch")"
      [[ "$(git -C "$src" rev-parse -q --verify "refs/heads/$ref" || true)" == "$labhead" ]] && continue
      # Nothing to hand over when the Lab head is already part of the source's BASE_BRANCH.
      if git -C "$src" cat-file -e "$labhead^{commit}" 2>/dev/null \
         && git -C "$src" merge-base --is-ancestor "$labhead" "$BASE_BRANCH"; then
        git -C "$src" branch -D "$ref" >/dev/null 2>&1 || true
        continue
      fi
    fi
    # A bundle avoids git's ownership check on the runner-owned Lab (no global git config is changed):
    # only commits the owner's repo lacks are packed when it shares history with the Lab.
    bundle="$(mktemp --suffix=.bundle)"
    srcsha="$(git -C "$src" rev-parse "$BASE_BRANCH")"
    if ! git -c safe.directory="$lab" -C "$lab" bundle create "$bundle" "refs/heads/$branch" "^$srcsha" >/dev/null 2>&1; then
      git -c safe.directory="$lab" -C "$lab" bundle create "$bundle" "refs/heads/$branch" >/dev/null 2>&1 || true
    fi
    if [[ ! -s "$bundle" ]]; then
      # Nothing newer than the source's BASE_BRANCH in this Lab (an empty bundle is refused): point the ref at BASE.
      git -C "$src" branch -f "$ref" "$BASE_BRANCH" 2>/dev/null
    else
      git -C "$src" fetch -q --no-tags "$bundle" "+refs/heads/$branch:refs/heads/$ref" 2>/dev/null \
        || { echo "cannot import $lab ($branch)" >&2; rm -f "$bundle"; continue; }
    fi
    rm -f "$bundle"
    head="$(git -C "$src" rev-parse --short "$ref")"
    srcbase="$(git -C "$src" rev-parse --short "$BASE_BRANCH")"
    ahead="$(git -C "$src" rev-list --count "$BASE_BRANCH..$ref")"
    behind="$(git -C "$src" rev-list --count "$ref..$BASE_BRANCH")"
    if ((ahead == 0)); then
      # Nothing to hand over from this Lab/repo (never touched, or already integrated): leave no branch behind.
      git -C "$src" branch -D "$ref" >/dev/null 2>&1 || true
      ((auto)) || echo "skip $name/$role: no commits beyond $BASE_BRANCH" >&2
      continue
    elif ((behind == 0)); then
      state="fast-forward from $BASE_BRANCH"
    else
      state="DIVERGENT: $BASE_BRANCH has $behind commits the branch does not have; needs rebase or merge"
    fi
    if ((auto)); then
      echo "$(date -u +%FT%TZ) $name: $ref -> $head ($ahead commits beyond $BASE_BRANCH; $state)"
      imported=$((imported + 1)); continue
    fi
    unpublished=0
    if git -C "$src" rev-parse -q --verify "refs/remotes/origin/$BASE_BRANCH" >/dev/null; then
      unpublished="$(git -C "$src" rev-list --count "origin/$BASE_BRANCH..$BASE_BRANCH")"
    fi
    shortstat="$(git -C "$src" diff --shortstat "$BASE_BRANCH...$ref" 2>/dev/null | sed 's/^ *//')"
    docs="$(git -C "$src" ls-tree -r --name-only "$ref" -- "docs/ai-tasks/$task" 2>/dev/null | wc -l)"
    rows+="| $name | $role | \`$ref\` | \`$srcbase\` | \`$head\` | $ahead | $state | ${shortstat:-—} | $unpublished | $docs |"$'\n'
    if ((ahead > 0)); then
      notes+="### $name · $role"$'\n'"$(git -C "$src" log --oneline -n 12 "$BASE_BRANCH..$ref" | sed 's/^/- /')"$'\n\n'
    fi
    gate_heads+=(--head "$name" "$role" "$src" "$ref")
    imported=$((imported + 1))
  done
done
((auto)) && exit 0

# Reports the read-only roles left in their outbox (Auditor, Security, Orchestrator): copied next to the owner's
# files so they survive the task and can be committed into the project's docs/ai-tasks/<task>/.
dest="${HANDOVER_ROOT:-$HOME/buzz-handover}/$project/$task"
host="${HANDOVER_SSH_HOST:-$(hostname -s)}"
reports=""
for f in "$base"/outbox/*/"$task"/*; do
  [[ -f "$f" ]] || continue
  role="${f#"$base"/outbox/}"; role="${role%%/*}"
  fname="$(basename "$f")"
  mkdir -p "$dest"
  if [[ -e "$dest/$fname" ]] && ! cmp -s "$f" "$dest/$fname"; then fname="$role-$fname"; fi
  install -m 0640 "$f" "$dest/$fname"
  reports+="- \`$fname\` ($role)"$'\n'
done
if [[ -n "$reports" ]]; then
  reports="The role reports (outbox) are copied to \`$dest\` on $(hostname -s):"$'\n'"$reports"
  reports+="From another computer: \`rsync -a $(id -un)@$host:$dest/ <local-dir>/\`"$'\n'
else
  reports="No report in the outbox for $task: the role reports exist only as messages in the Buzz channel."$'\n'
fi
fetch=""
if ((${#remote_repos[@]})); then
  fetch="The repos below have no local clone on RTX; the branches are in bare repos on RTX. From your clone, on any computer with SSH to RTX:"$'\n\n'
  for entry in "${remote_repos[@]}"; do
    fetch+="- ${entry%%|*}: \`git fetch ssh://$(id -un)@$host${entry#*|} '+refs/heads/buzz/$task/*:refs/remotes/rtx/buzz/$task/*'\`"$'\n'
  done
  fetch+=$'\n'"After the fetch, the branches in the table are \`rtx/buzz/$task/<role>\` (read the \"Local branch\" column with the \`rtx/\` prefix)."$'\n'
fi

((imported > 0)) || { echo "nothing to hand over: no writing role has commits beyond $BASE_BRANCH (already integrated?)" >&2; exit 0; }

if [[ -n "$skip_gate" ]]; then
  gate="Handover gate: SKIPPED by the Owner (--skip-gate): $skip_gate. Plan approval and verdicts were not checked by the script."
  echo "handover gate skipped: $skip_gate" >&2
else
  gate_status=0
  gate="$(python3 -I "$here/handover_gate.py" --task "$task" --base-branch "$BASE_BRANCH" \
    --ids "${IDS_FILE:-$HOME/buzz-home/projects/$project/ids}" --approvers "${GATE_APPROVERS:-owner}" \
    --reader "${BUZZ_READER:-$HOME/bin/buzz-claude}" --approval-words "${GATE_APPROVAL_WORDS:-approved}" \
    "${gate_bases[@]}" "${gate_heads[@]}")" || gate_status=$?
  if ((gate_status != 0)); then
    for ((i = 0; i < ${#gate_heads[@]}; i += 5)); do
      git -C "${gate_heads[i + 3]}" branch -D "${gate_heads[i + 4]}" >/dev/null 2>&1 || true
    done
    printf '%s\n' "$gate" >&2
    echo "hand-over refused (gate exit $gate_status); the buzz/$task/* branches were removed." \
      "Fix the thread (PLAN, approval, VERDICT lines) or run again with --skip-gate \"<reason>\"." >&2
    exit 3
  fi
fi

table="| Repo | Role | Local branch | $BASE_BRANCH now | Lab head | New commits | State | Diff | Unpublished on origin/$BASE_BRANCH | docs/ai-tasks/$task files |"$'\n'
table+="|---|---|---|---|---|---|---|---|---|---|"$'\n'"$rows"
[[ -r "$template" ]] || { echo "template missing: $template" >&2; exit 1; }
{
  while IFS= read -r line; do
    case "$line" in
      *"{{TABLE}}"*) printf '%s\n%s\n' "$table" "$notes" ;;
      *"{{FETCH}}"*) [[ -n "$fetch" ]] && printf '%s\n' "$fetch" ;;
      *"{{REPORTS}}"*) printf '%s\n' "$reports" ;;
      *"{{GATE}}"*) printf '%s\n' "$gate" ;;
      *) line="${line//\{\{PROJECT\}\}/$project}"; line="${line//\{\{TASK\}\}/$task}"; line="${line//\{\{BASE\}\}/$BASE_BRANCH}"; printf '%s\n' "$line" ;;
    esac
  done <"$template"
}
echo "imported $imported Lab branch(es) as buzz/$task/<role>; nothing was merged or pushed" >&2
