#!/usr/bin/env bash
# Prepare isolated Buzz agents for one project.
# Usage: sudo bash infra/buzz/agents/install_project.sh <project> <runner-user> [options]
#   --branch <name>    base branch of the mirror (default: main)
#   --code <CODE>      short code used in agent names, e.g. PB (default: project)
#   --title <Title>    display title of the project (default: project)
#   --roles "<list>"   roles to enable (default: "orch dev audit"); see infra/buzz/roles/
# Example:
#   sudo bash infra/buzz/agents/install_project.sh projb projb-runner --code PB \
#     --title ProjB --roles "orch dev audit security ux brainstorm"
#
# Creates the runner user, /srv/agents/<project>, the shared runtime in
# /opt/buzz-agents (including the role library and skills), the systemd template
# buzz-agent-<project>@.service and a sudoers rule letting owner start/stop/restart/status
# only this project's role units. It does not start agents: identities, secrets and
# Codex logins come next (provision_project.sh). Re-running is safe and also updates the
# shared runtime and the project's role list.
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "run with sudo" >&2; exit 1; }

usage() { echo "usage: install_project.sh <project> <runner-user> [--branch B] [--code C] [--title T] [--roles \"r1 r2\"]" >&2; exit 2; }
project="${1:-}"; runner="${2:-}"
[[ -n "$project" && -n "$runner" ]] || usage
shift 2
branch=main; code="$project"; title="$project"; roles_list="orch dev audit"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --branch) branch="${2:?}"; shift 2 ;;
    --code)   code="${2:?}"; shift 2 ;;
    --title)  title="${2:?}"; shift 2 ;;
    --roles)  roles_list="${2:?}"; shift 2 ;;
    *) usage ;;
  esac
done
owner=owner
[[ "$project" =~ ^[a-z0-9-]+$ && "$runner" =~ ^[a-z][a-z0-9-]*$ ]] || { echo "invalid names" >&2; exit 2; }
[[ "$branch" =~ ^[A-Za-z0-9._/-]+$ ]] || { echo "invalid branch" >&2; exit 2; }
[[ "$code" =~ ^[A-Za-z0-9-]+$ && "$title" =~ ^[A-Za-z0-9\ ._-]+$ ]] || { echo "invalid code or title" >&2; exit 2; }
read -r -a roles <<<"$roles_list"
for role in "${roles[@]}"; do
  [[ "$role" =~ ^[a-z]+$ ]] || { echo "invalid role: $role" >&2; exit 2; }
done

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
roles_src="$here/../roles"
for role in "${roles[@]}"; do
  [[ -f "$roles_src/$role.role" && -f "$roles_src/$role.md" ]] || { echo "unknown role: $role" >&2; exit 2; }
done
runtime=/opt/buzz-agents
# Seed for the shared runtime on first install: a directory with node/, acp/ and bin/ (Buzz binaries).
runtime_src="${RUNTIME_SRC:-}"
base="/srv/agents/$project"
owner_home="$(getent passwd "$owner" | cut -d: -f6)"

# 1. Runner identity: no login shell, no docker group.
if id "$runner" >/dev/null 2>&1; then
  # Only dedicated system accounts with the expected home may be used as runner.
  [[ "$(id -u "$runner")" -lt 1000 && "$(getent passwd "$runner" | cut -d: -f6)" == "/var/lib/$runner" ]] \
    || { echo "ERROR: $runner is not a dedicated runner account" >&2; exit 1; }
else
  useradd --system --create-home --home-dir "/var/lib/$runner" \
    --shell /usr/sbin/nologin --user-group "$runner"
fi
if id -nG "$runner" | tr ' ' '\n' | grep -qx docker; then
  echo "ERROR: $runner must not belong to docker" >&2
  exit 1
fi
chmod 700 "/var/lib/$runner"
# The runner may have a primary group with another name (e.g. an account created earlier).
runner_group="$(id -gn "$runner")"

# 2. Shared runtime (Node, ACP adapters, Buzz binaries), world-readable, root-owned.
if [[ ! -x "$runtime/bin/buzz-acp" ]]; then
  [[ -d "$runtime_src" ]] || { echo "ERROR: first install needs RUNTIME_SRC=<dir with node/ acp/ bin/>" >&2; exit 1; }
  install -d -m 0755 "$runtime"
  cp -a "$runtime_src/node" "$runtime_src/acp" "$runtime_src/bin" "$runtime/"
fi
install -m 0755 -o root -g root "$here/run_agent.sh" "$here/codex_login.sh" "$here/lab_sync.sh" "$here/sync_labs.sh" "$runtime/"
# Owner-side tools live here too, so cron and the owner use one stable, root-owned copy.
install -m 0755 -o root -g root "$here/refresh_mirrors.sh" "$here/import_lab.sh" "$here/autosync.sh" \
  "$here/measure_tokens.py" "$here/handover_gate.py" "$here/buzz_activity.sh" "$runtime/"
install -d -m 0755 "$runtime/templates"
install -m 0644 "$here/../templates/"* "$runtime/templates/"

# 2b. Role library and skills. Skills named by a role come from the repo
#     (infra/buzz/roles/skills) first, then from the owner's ~/.claude/skills.
rm -rf "$runtime/roles"
install -d -m 0755 "$runtime/roles" "$runtime/skills"
install -m 0644 "$roles_src"/*.role "$roles_src"/*.md "$runtime/roles/"
for dir in "$roles_src"/skills/*/; do
  [[ -d "$dir" ]] || continue
  name="$(basename "$dir")"
  rm -rf "${runtime:?}/skills/$name"
  cp -r "$dir" "$runtime/skills/$name"
done
for file in "$roles_src"/*.role; do
  skills="$( . "$file"; echo "${SKILLS:-}" )"
  for name in $skills; do
    [[ "$name" =~ ^[a-z0-9-]+$ ]] || { echo "invalid skill name: $name" >&2; exit 2; }
    if [[ ! -d "$runtime/skills/$name" ]]; then
      src="$owner_home/.claude/skills/$name"
      if [[ -d "$src" && ! -L "$src" ]]; then
        # No dereferencing: a skill containing symlinks could pull arbitrary files in as root.
        if find "$src" -type l | grep -q .; then
          echo "WARNING: skill $name contains symlinks, skipped" >&2
        else
          cp -rP "$src" "$runtime/skills/$name"
        fi
      else
        echo "WARNING: skill $name not found in repo or $owner_home/.claude/skills" >&2
      fi
    fi
  done
done
chown -R root:root "$runtime"
chmod -R a+rX,go-w "$runtime"

# 3. Project directory: owned by owner, readable by the runner group;
#    the runner writes only worktrees/, logs/ and outbox/ (reports of read-only roles, kept
#    after the task; import_lab.sh collects them). ACLs keep owner's access to files the
#    runner creates.
install -d -m 0755 /srv/agents
install -d -m 2750 -o "$owner" -g "$runner_group" "$base" "$base/repos" "$base/secrets"
install -d -m 2770 -o "$owner" -g "$runner_group" "$base/worktrees" "$base/logs" "$base/outbox"
for dir in "$base/worktrees" "$base/logs" "$base/outbox"; do
  setfacl -m "u:$owner:rwx" -m "d:u:$owner:rwX" -m "d:g:$runner_group:rwX" "$dir"
done
[[ ! -L "$base" && ! -L "$base/worktrees" && ! -L "$base/logs" && ! -L "$base/outbox" && ! -L "$base/project.env" ]] \
  || { echo "ERROR: symlink inside $base" >&2; exit 1; }
envtmp="$base/.project.env.tmp"
printf 'RUNNER_USER=%s\nBASE_BRANCH=%s\nCODE=%s\nTITLE="%s"\nROLES="%s"\n' \
  "$runner" "$branch" "$code" "$title" "${roles[*]}" >"$envtmp"
# Keep owner-added settings (REPO_SRC_*, SKILLS_<ROLE>, ...) across re-installs.
if [[ -f "$base/project.env" ]]; then
  grep -v -E '^(RUNNER_USER|BASE_BRANCH|CODE|TITLE|ROLES)=' "$base/project.env" >>"$envtmp" || true
fi
chown "$owner:$runner_group" "$envtmp"
chmod 0640 "$envtmp"
mv -f "$envtmp" "$base/project.env"

# 4. systemd template for this project; every enabled role starts at boot
#    (roles with SLEEP_AFTER release their workers when idle).
unit="buzz-agent-$project@.service"
sed -e "s/@PROJECT@/$project/g" -e "s/@RUNNER@/$runner/g" -e "s/@GROUP@/$runner_group/g" \
  "$here/buzz-agent.service.tmpl" >"/etc/systemd/system/$unit"
chmod 0644 "/etc/systemd/system/$unit"
# Lab sync: the agents' Labs follow their mirrors (fast-forward only), once a minute, as the runner.
for kind in service timer; do
  sed -e "s/@PROJECT@/$project/g" -e "s/@RUNNER@/$runner/g" -e "s/@GROUP@/$runner_group/g" \
    "$here/buzz-labsync.$kind.tmpl" >"/etc/systemd/system/buzz-labsync-$project.$kind"
  chmod 0644 "/etc/systemd/system/buzz-labsync-$project.$kind"
done
systemctl daemon-reload
systemctl enable --now "buzz-labsync-$project.timer" >/dev/null
for role in "${roles[@]}"; do
  systemctl enable "buzz-agent-$project@$role.service" >/dev/null
done
# Roles dropped from the list are stopped and disabled.
for file in "$roles_src"/*.role; do
  role="$(basename "$file" .role)"
  [[ " ${roles[*]} " == *" $role "* ]] || systemctl disable --now "buzz-agent-$project@$role.service" >/dev/null 2>&1 || true
done

# 5. Least-privilege sudoers for owner: only these units, explicit names.
sudoers="/etc/sudoers.d/buzz-agents-$project"
tmp="$(mktemp)"
{
  echo "# Buzz agents for $project: manage units only"
  for verb in start stop restart status; do
    for role in "${roles[@]}"; do
      echo "$owner ALL=(root) NOPASSWD: /usr/bin/systemctl $verb buzz-agent-$project@$role.service"
    done
  done
} >"$tmp"
visudo -cf "$tmp" >/dev/null
# sudo ignores files whose name contains a dot, so the temporary name is never active.
install -m 0440 "$tmp" "$sudoers.tmp"
mv -f "$sudoers.tmp" "$sudoers"
rm -f "$tmp"

echo "prepared $project: runner=$runner base=$base branch=$branch roles=${roles[*]}"
echo "next: provision_project.sh $project (identities, channel, secrets), then Codex login for orch"
