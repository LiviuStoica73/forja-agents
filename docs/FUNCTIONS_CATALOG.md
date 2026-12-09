# Forja — catalog of scripts and contracts

Before writing a new script, search here and in `infra/`. Extend an existing script when it already does
half the job. Each script has `Usage:` and its rules in its header; the details are there.

Columns: **Who** = the user that runs it; **Writes** = what it modifies.

## Installation and provisioning

| Script | Who | Writes | Purpose |
|---|---|---|---|
| `infra/buzz/agents/install_project.sh` | root (`sudo`) | runner user, `/srv/agents/<p>`, `/opt/buzz-agents`, units, sudoers, timer | installs/reinstalls a project and the shared runtime; idempotent, keeps the extra lines in `project.env` |
| `infra/buzz/agents/provision_project.sh` | owner | Buzz channel, identities, `secrets/`, mirrors, `team.md` | owner-side provisioning after installation; `--dry-run` |
| `infra/buzz/agents/render_team.sh` | owner | `/srv/agents/<p>/team.md` | composes the team protocol from `roles/team-header.md` + `<role>.md` |
| `infra/buzz/agents/codex_login.sh` | runner | `~runner/codex-<role>` | Codex login with a ChatGPT account (device code) |
| `infra/buzz/migrate_relay_host.sh` | owner | relay DB, `.env` | moves the community to another host (backup first) |

## Running agents

| Script | Who | Writes | Purpose |
|---|---|---|---|
| `infra/buzz/agents/run_agent.sh` | runner (systemd) | the role's Lab, `logs/` | starts a role: provider/model from `<role>.role`, "ro" Lab locking, fast-forward sync; optional heartbeat (`HEARTBEAT_<ROLE>` + `CHANNEL` in `project.env`, prompt `roles/<role>.heartbeat.md`) |
| `infra/buzz/agents/lab_sync.sh` | (sourced) | Lab | the rules for bringing a Lab up to date; never loses the role's work |
| `infra/buzz/agents/sync_labs.sh` | runner (timer) | Labs | periodic sync Lab ← mirror |
| `infra/buzz/agents/buzz-agent.service.tmpl` | — | — | the systemd unit per project/role (isolation) |
| `infra/buzz/agents/buzz-labsync.{service,timer}.tmpl` | — | — | the sync timer |

## Synchronization and handoff

| Script | Who | Writes | Purpose |
|---|---|---|---|
| `infra/buzz/agents/refresh_mirrors.sh` | owner | `repos/*.git` | mirror ← the Owner's repo (`REPO_SRC_*`); `--dry-run`, refuses to rewrite history |
| `infra/buzz/agents/autosync.sh` | owner (cron) | mirrors, `buzz/<role>` branches | refresh + automatic import, every minute |
| `infra/buzz/agents/enable_autosync.sh` | owner | crontab | enables/disables autosync |
| `infra/buzz/agents/import_lab.sh` | owner | `buzz/<task>/<role>` branches, `~/buzz-handover/` | brings the delivery into the project and writes the handover prompt; refuses (exit 3) when the gate fails; `--skip-gate "<reason>"` |
| `infra/buzz/agents/handover_gate.py` | owner (from `import_lab.sh`) | — | the handover gate: reads the task thread with `~/bin/buzz-claude` and requires the Owner's approval of the current `PLAN <task>`, commits after the first approval and a passing `VERDICT <task> <sha40>` from every reviewer in the plan on the head (only `docs/ai-tasks/<task>/` after it); tests `test_handover_gate.py`, `test_import_lab_gate.sh` |
| `infra/buzz/templates/PROMPT_TASK_HANDOVER.md` | — | — | the prompt for the project's Claude Code session |

## Observation

| Script | Who | Writes | Purpose |
|---|---|---|---|
| `infra/buzz/agents/buzz_activity.sh` | owner | — | what the agents are doing now (CPU, last log, processes); `--watch` |
| `infra/buzz/agents/measure_tokens.py` | runner | — | Claude/Codex token consumption over a time window |
| `infra/buzz/bin/buzz-claude` | owner | Buzz messages | Buzz CLI with the Claude identity; only get/search/send/edit, requires `BUZZ_CLAUDE_TAG` |

## Roles and skills

| File | Content |
|---|---|
| `infra/buzz/roles/<role>.role` | `ROLE_TITLE`, `PROVIDER`, `MODEL`, `EFFORT`, `LAB_ACCESS` (rw/ro), `SLEEP_AFTER`, `LISTENS_TO`, `SKILLS` |
| `infra/buzz/roles/<role>.md` | the role's protocol |
| `infra/buzz/roles/team-header.md` | rules common to all roles |
| `infra/buzz/roles/skills/learn-project/` | generates `docs/agents/REPO_MAP.md` (rw roles only, Claude) |
| `infra/buzz/roles/skills/brainstorm/` | the Brainstorming conversation |

Per-project overrides: `SKILLS_<ROLE>` in `project.env`; per role: `AGENT_PROVIDER`, `AGENT_MODEL`,
`AGENT_EFFORT` in `secrets/<role>.env`.

## Other

| Script | Purpose |
|---|---|
| `infra/gpu-lease-manager/` | opt-in service that serializes GPU access; does not stop processes |
| `scripts/check_repository_safety.sh` | CI: no project data and no secrets |
| `scripts/merge_pr.sh` | controlled merge, requires `FORJA_MERGE_APPROVED=1` |

## Forbidden duplicates

- a second way to start an agent outside `run_agent.sh`;
- Lab sync outside `lab_sync.sh`;
- sending to Buzz as Claude outside `buzz-claude`;
- manually copying roles into `/opt/buzz-agents/roles` (this is done via `install_project.sh`).
