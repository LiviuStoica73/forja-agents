# Buzz — relay and agents (the current implementation of Forja)

A closed Buzz relay, reachable only inside the tailnet, plus the per-project agents. It is not a dependency
of any project's runtime and receives no real data. State summary: `docs/INFRA.md`.

## Where it runs

| Item | Value |
|---|---|
| Deploy directory (outside the repo) | `/home/owner/buzz-home/` (mode `700`) |
| Base Compose | `deploy/compose/compose.yml` from `block/buzz` @ `bd1ff00` |
| Relay override | `infra/buzz/compose.relay.yml` (this repo) |
| Compose project | `forja-buzz` |
| Relay | `ghcr.io/block/buzz@sha256:af083e15…5da74` (main, revision `b9e851d`) |
| Endpoint | `ws://localhost:3000`, published only on `127.0.0.1` |
| Secrets | `/home/owner/buzz-home/.env`, `owner.keypair`, `relay.keypair`, `s3.json` — mode `600`, not versioned and not displayed |

## Deviation from upstream

The MinIO images on `quay.io` became private (401 on 2026-10-07), and
Docker Hub no longer offers them. The `minio` service runs **SeaweedFS 4.48** (S3,
Apache 2.0) under the same name and port, and `minio-init` creates the bucket with
`aws-cli`. The relay itself was not modified.

## Operation

```bash
cd /home/owner/buzz-home
C="docker compose -p forja-buzz -f compose.yml -f compose.relay.yml"
$C ps                     # status
$C up -d                  # start (the relay becomes healthy in ~90 s)
$C stop                   # stop without deleting volumes
curl -fsS http://127.0.0.1:3000/_liveness
```

Volumes: `forja-buzz_buzz-{postgres,redis,minio,git}-data`. A backup needs
`.env` plus a Postgres dump and the git/minio volumes. `down -v` is not used
without approval.

## Remote and phone access (OLD-021)

The relay is published only inside the tailnet, not on the public internet. **`tailscale funnel`
is not used.**

1. RTX: Tailscale installed, `sudo tailscale up --operator=owner`; in the Tailscale console
   enable MagicDNS and HTTPS Certificates.
2. RTX: `tailscale serve --bg 3000` → `https://<rtx>.<tailnet>.ts.net`.
3. RTX: `infra/buzz/migrate_relay_host.sh <rtx>.<tailnet>.ts.net` takes a backup
   (`pg_dump`, `.env`) and renames the community. Then update `RELAY_URL`/media/CORS
   and the agents' address, after which the agents are restarted.
4. Mac and phone: the Tailscale app, same account; Buzz Desktop → "Join a community"
   → `wss://<rtx>.<tailnet>.ts.net`.
5. Phone: pairing from Buzz Desktop → Settings → Mobile (QR + 6-digit SAS code).
   Requires the `pairing` service from `compose.relay.yml` (`buzz-pair-relay`, 127.0.0.1:3100),
   `tailscale serve --bg --https=8443 3100` and `BUZZ_PAIRING_RELAY_URL=wss://<rtx>.<tailnet>.ts.net:8443`
   in `.env`.

A relay restart (~90 s) temporarily produces `502 Bad Gateway` in clients.

The community is bound to a single host, and NIP-42 checks the URL. After the migration,
`ws://localhost:3000` and the VS Code tunnel on port 3000 no longer work for
Buzz; all clients use the `.ts.net` address.

## Agents for other projects (OLD-022)

Generic, in `infra/buzz/agents/`. First project: **ProjB** (`projb`, channel `ProjB`).

1. `sudo bash infra/buzz/agents/install_project.sh <project> <runner> [branch]` creates
   the user (without Docker), `/srv/agents/<project>/`, the shared runtime `/opt/buzz-agents`,
   the `buzz-agent-<project>@{orch,dev,audit}` units and the sudoers rule. Rerunning is safe.
2. Codex login: `sudo -u <runner> /opt/buzz-agents/codex_login.sh orch`
   (a ChatGPT account).
3. Owner-side (owner): `git clone --mirror` mirror in `repos/` without a remote, Nostr
   identities (`buzz-admin generate-key/add-member`), channel members, profile + avatar,
   `secrets/<role>.env` with allowlist, `claude.env`, `relay.env`, `team.md` from `render_team.sh`.
4. `sudo systemctl start buzz-agent-<project>@<role>.service`.

Isolation (the systemd unit): `ProtectSystem=strict`, `ProtectHome=yes`, writes only to
`/srv/agents/<project>` and the runner's home, network blocked to loopback/LAN/Docker
(DNS allowed); `/home` inaccessible.

Avatars: role code (ORC/DEV/AUD) + project, one color per project.

## Role library (OLD-023)

Roles are defined once in `infra/buzz/roles/` and replicated into each project:

| Role | Provider / model | Lab | Sleep |
|---|---|---|---|
| `orch` Orchestrator | Codex (ChatGPT account) | read | — |
| `dev` Developer | Claude Sonnet, effort high | write | — |
| `audit` Auditor | Claude Opus, effort medium | read | — |
| `security` Security | Claude Opus, effort high | read | 900 s |
| `ux` UI/UX | Claude Sonnet, effort medium | write | 900 s |
| `brainstorm` Brainstorming | Claude Opus, effort high | read | 900 s |

- `<role>.role`: provider, model, effort, Lab access, sleep (`SLEEP_AFTER` → `--lazy-pool --idle-pool-sleep`),
  skills, who it receives messages from (`LISTENS_TO`). `<role>.md`: the role's protocol for `team.md`.
- The skills in `roles/skills/` belong to the repo (`learn-project`, `brainstorm`); the others
  (`code-reviewer`, `secure-code-guardian`, `ui-ux-pro-max`) are taken from `~/.claude/skills` at install time.
  Per-project extras: `SKILLS_<ROLE>="a b"` in `project.env`.
- Conversation language: `TEAM_LANGUAGE="English"` in `project.env` (default English; e.g. `"Romanian"`).
  `render_team.sh` writes it into `team.md`; re-render and restart the agents after a change.
  Code, commits and code comments stay in English.
- Per-project tools (pinned SDK, PostgreSQL binaries, etc.): `EXTRA_PATH="/path/a:/path/b"` in `project.env`;
  absolute paths only, appended to the end of `PATH`, so they cannot override the runtime's binaries.
- Follow-up without a mention: `HEARTBEAT_ORCH=<seconds>` (minimum 600) and `CHANNEL=<channel uuid>` in
  `project.env` wake the Orchestrator periodically with `roles/orch.heartbeat.md`: it follows up hand-offs with no
  answer for over 60 minutes and applies point 4 of its role (L1/L2 decisions with no answer in 30 minutes). Buzz
  Attention (timers and watches stored on the relay) is run by hosts such as Buzz Desktop, not by headless
  `buzz-acp`; the `buzz-acp` heartbeat is the equivalent available there. `buzz-acp` skips a heartbeat while the role
  is working or asleep, so it is only for roles without `SLEEP_AFTER`. Each heartbeat is a model turn; off by default.
- The Labs of "read" roles are locked at startup: working files lose write permission
  (`chmod a-w`, excluding `.git`), and `run_agent.sh` unlocks and relocks them on every start.
  Tested: `touch` in the Brainstorming Lab gives `Permission denied`. It protects against accidental
  writes, it is not a sandbox; the hard barrier remains systemd isolation (writes only to the project directory).
  For "read" Claude roles, the Lab also gets `.claude/settings.local.json` (deny on Edit/Write/commit/push).
- A project with several repos has several mirrors in `repos/`; the Lab becomes a directory with one clone per repo
  (ProjC: `ProjC`, `projc-backend`, `projc-frontend`).
- Agents are named after the role (no project prefix); `provision_project.sh` sets it from code, without recreation.
- The "Claude Code (assistant)" identity (`~/buzz-home/claude.keypair`) is added automatically to the allowlist
  of every role. Claude Code sessions write to Buzz only with it, never with the Owner's key.
- Per-role overrides in `/srv/agents/<project>/secrets/<role>.env` (kept on reprovisioning):
  `AGENT_PROVIDER=claude|codex`, `AGENT_MODEL`, `AGENT_EFFORT`; to revert: delete the line and restart.
- A runner may have a primary group whose name differs from its own; the installer uses `id -gn`.

### Refreshing mirrors and Labs

The mirrors in `repos/` have no remote and the agents work on a snapshot; your commits
not published on GitHub do not reach them on their own. The procedure (valid for any project):

1. `infra/buzz/agents/refresh_mirrors.sh <project> --dry-run` shows how many commits the mirrors
   are behind, whether there are unpublished commits and whether the source has uncommitted changes.
   The source of each mirror: `--from <repo>=<path-or-url>` or `REPO_SRC_<REPO>=<path-or-url>` in
   `/srv/agents/<project>/project.env` (once). Only what is committed on `BASE_BRANCH` is copied.
2. The same script, without `--dry-run`, updates the mirrors (it refuses an update that rewrites history
   without `--force`). It does not push anywhere.
3. The Labs are updated at the agent's next start (`run_agent.sh`, fast-forward only; a Lab
   with uncommitted changes or its own commits is not touched and is logged). `--restart` restarts
   the project's units; it interrupts any task in progress.
4. The write roles (Developer, UI/UX) run `git fetch origin` before a new task and report
   the base commit; all roles report the commit they read.

### Automatic synchronization (no manual steps before and after)

- **Towards the agents:** `autosync.sh` (your cron, 1 minute) runs `refresh_mirrors.sh --quiet`: each repo's mirror follows
  `BASE_BRANCH` from your repo (`REPO_SRC_*` in `project.env`). A systemd timer, `buzz-labsync-<project>.timer` (running as
  the runner), runs `sync_labs.sh`: the Labs follow the mirror (fast-forward; a Lab with uncommitted changes or its own
  unintegrated work is not touched). A commit of yours therefore reaches the agents within 1–2 minutes, without a restart.
- **Towards you:** the same cron runs `import_lab.sh <project> --auto`, which keeps in your repos one branch
  `buzz/<role>` at the head of each write role's Lab (only if it has commits on top of `BASE_BRANCH`). It does not merge, check out or push.
- **Activation:** `sudo bash infra/buzz/agents/install_project.sh …` (installs the timer and copies the scripts into
  `/opt/buzz-agents`, used by cron), then `infra/buzz/agents/enable_autosync.sh <project>…` (adds the line to your crontab;
  `--disable` removes it). Logs: `~/buzz-home/autosync.log` and `/srv/agents/<project>/logs/labsync.log`.
- **What remains manual:** a commit made right before an objective may be delayed by up to ~2 minutes (run
  `refresh_mirrors.sh <project>` so you don't wait); a Lab with unintegrated work only realigns after it or you integrate that work.

### Finishing an objective and handover into the project

The Buzz team delivers locally; integration, push and deploy belong to the project (the Owner + the project's Claude Code session).

1. **In Buzz:** the task folder is written to files, not only in the channel, using the project's schema (`docs/ai-tasks/README.md`):
   the Developer in the Lab (`00_BRIEF`, `01_IMPLEMENTATION_CONTRACT`, `02_DEVELOPER_REPORT`, `04_FIX_REPORT`), the roles with a read-only
   Lab in `/srv/agents/<project>/outbox/<role>/<task-id>/` (`03_REVIEW_REPORT`, `03b_SECURITY_REPORT`, `05_DECISION_PROPOSAL`).
   After the final verdicts, the Orchestrator asks the Developer for the handoff package `docs/ai-tasks/<task>/HANDOFF.md` (SHA per repo,
   tests and environment, migrations and their command, read-only SQL for production, deploy order, new functions for the catalog, what was not
   verified), then posts the final report.
2. **Handover:** `infra/buzz/agents/import_lab.sh <project> <task-id> > prompt.md` brings the write roles' Labs into
   your repos as `buzz/<task-id>/<role>` branches (it does not merge, push or check out), copies the reports from the outbox into
   `~/buzz-handover/<project>/<task-id>/` and writes the prompt for the project's Claude Code, filled in with the table: bases, heads, how many
   commits, fast-forward or diverged, how many commits a push will publish. The template:
   `templates/PROMPT_TASK_HANDOVER.md`. If a Lab has nothing new relative to `main`, it gets no branch.
   **The handover gate** (`handover_gate.py`) reads the task thread in Buzz (with the read-only "Claude Code
   (assistant)" identity) and refuses the handover, removing the branches it just created (exit 3), if: the current
   plan (the Orchestrator's message whose first line is `PLAN <task> | review: audit[, security]`) is not followed by a
   message starting with "Approved" (`GATE_APPROVAL_WORDS` in `project.env` adds the word of your team language)
   signed by an approver (`GATE_APPROVERS`, default `owner`; e.g. `"owner claude"` with `CLAUDE_PUB` in `ids` to delegate);
   a delivered commit is older than the first approval; a reviewer named in the plan has not signed, as its latest
   sign-off on the head, `VERDICT <task> <sha40> <passing verdict>` with its own key (after the reviewed SHA only commits
   inside `docs/ai-tasks/<task>/` are allowed). The Owner's key never reaches the runner, so agents cannot forge the
   approval; the reviewers' keys and the commit times live with the agents, so those checks catch skipped, stale or
   out-of-order steps, not a hostile agent. Explicit bypass: `--skip-gate "<reason>"`, written into the prompt. `--auto`
   is not gated: its `buzz/<role>` branches are for viewing only and are not integrated.
   A project developed on another computer (no local clone in `REPO_SRC_*`, e.g. ProjD on the Mac) receives the branches in a bare
   repo `~/buzz-import/<project>/<repo>.git` on RTX, and the prompt contains the `git fetch ssh://…` and `rsync` commands for
   the clone and the reports on the other computer (`HANDOVER_SSH_HOST` in `project.env` if the RTX name differs from `hostname -s`).
3. **In the project:** you paste the prompt into the project's Claude Code. It verifies independently, runs the production checks (read-only),
   documents (a gate before integration: the reports in `docs/ai-tasks/<task-id>/`, the canonical documents from `HANDOFF.md`),
   asks for approval for migration, push and deploy, then records the result.
4. **Closing the loop:** automatic, via the cron and timer above (a Lab whose commits already exist in `origin`,
   even rebased or cherry-picked, is reset). The write roles run `git fetch origin` and `reset --hard origin/HEAD` anyway after being told the task is integrated.
5. **Consumption:** `measure_tokens.py` (with `sudo -u <runner>`) and the comparison report.

Installation and provisioning for a project:

```bash
sudo bash infra/buzz/agents/install_project.sh <project> <runner> --code <CODE> --title <Title> \
  --roles "orch dev audit security ux brainstorm"
infra/buzz/agents/provision_project.sh <project> --channel <channel> --repo <git-url> [--repo <git-url2>] \
  [--description <text>] [--claude-from projb] [--no-buzz-project] [--dry-run]
sudo -u <runner> /opt/buzz-agents/codex_login.sh orch      # once per runner
sudo systemctl start buzz-agent-<project>@<role>.service
```

`provision_project.sh --dry-run` shows the plan without making changes. The private keys stay in
`~/buzz-home/projects/<project>/` (700) and in `/srv/agents/<project>/secrets/` (640); they are not displayed.

Installed projects (2026-10-12): `proja` (`proja-runner`, channel `ProjA`), `projb` (`projb-runner`, channel `ProjB`),
`projc` (`projc-runner`, channel `ProjC`), `projd` (`projd-runner`, channel `ProjD`), all with the 6 roles.
The runtime (`/opt/buzz-agents`) is refreshed by rerunning `install_project.sh` for any project.
Agents read `team.md` and the allowlist only at startup: after `provision_project.sh`, restart the units.
