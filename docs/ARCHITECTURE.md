# Forja — agent orchestration architecture
## Buzz-native orchestration

**Version:** 4.0
**Date:** 2026-10-07
**Status:** canonical source for development orchestration in the projects served by Forja (originally written for ProjA; moved to Forja on 2026-10-17)
**Evidence:** `docs/ai-tasks/OLD-020/` (E1–E3, analysis, verdict), `infra/buzz/`.
Current installation state: `docs/INFRA.md` (takes precedence over this document for operational details).

This document is self-contained. Maturity labels follow `docs/FEATURES.md`.

---

## 1. The decision

ProjA development is orchestrated through a dedicated **Buzz** relay (`block/buzz`), in
which the human and the AI agents are members of the same channels. An **Orchestrator** agent
receives the objective, delegates it to a **Developer**, sends the result to an independent
**Auditor** and reports to the Owner.

The development plane is separate from the application runtime. A Buzz outage
stops orchestration, not the ProjA application. Working directly with Claude Code or Codex remains
available at all times.

## 2. Components

```text
Owner — Buzz Desktop (Mac) / Buzz mobile (Android)
        │  wss, tailnet only
        ▼
Tailscale serve  https://relay-host.example.ts.net        → relay   (tailnet only)
                 https://relay-host.example.ts.net:8443   → pairing (tailnet only)
        │
        ▼
RTX ─ Buzz relay (Docker Compose "forja-buzz", 127.0.0.1:3000)
      ├── Postgres 17 · Redis 7 · SeaweedFS (S3) · git volume
      ├── buzz-pair-relay (127.0.0.1:3100) — device pairing (NIP-AB)
      │
      └── agents (systemd buzz-agent-<project>@<role>, one Linux runner per project)
            ├── Orchestrator — Codex (codex-acp) / ChatGPT account
            ├── Developer, Auditor, Security, UI/UX, Brainstorming
            │                — Claude Code (claude-agent-acp) / API key or Claude Code token
            └── each role with its own Lab: clones from the local mirror
                 /srv/agents/<project>/repos/*.git (no GitHub remote)
```

| Component | Status | Reference |
|---|---|---|
| Closed relay, images pinned by digest | `IMPLEMENTED` | `01_E1_REPORT.md`, `infra/buzz/` |
| Claude agent in a channel | `PILOT_VALIDATED` | `02_E2_REPORT.md` |
| Orchestrator → Developer → Auditor | `PILOT_VALIDATED` (synthetic, L1) | `03_E3_REPORT.md` |
| systemd agents, restart after reboot | `IMPLEMENTED`; real reboot not verified | `install_systemd.sh` |
| HTTPS tailnet access (Mac, phone) | `IMPLEMENTED` — RTX, Mac, Android in the tailnet | §6 |
| Mobile app (QR pairing) | `IMPLEMENTED` — pairing succeeded 2026-10-07; the mobile client is an upstream preview | §6 |
| Separate Linux user per role | `PLANNED` | §5 |

## 3. Roles and protocol

| Role | Does | Does not |
|---|---|---|
| Owner | sets objectives, approves merge/deploy/real data | — |
| Orchestrator | conversation, 3-phase plan (discussion → plan → "Approved" → execution), delegates, requests review, max. 2 fix cycles, final report | does not write code, does not review |
| Developer | implements in its Lab, tests, commits locally; on its first task runs `learn-project` (`docs/agents/REPO_MAP.md`) | push, files outside the contract |
| Auditor | fetches the SHA into a clone under `/tmp`, reads the diff, runs the tests, gives a verdict | does not modify the Developer's Lab |
| Security | security audit on request, read-only, verdict `NO FINDINGS` / `FINDINGS` / `BLOCKING` | does not exploit, does not modify |
| UI/UX | proposal (variants, states, accessibility), then implementation in the interface files | business logic, APIs |
| Brainstorming | conversation with the Owner (skill `brainstorm`), conclusion saved as a note and a formulated objective | code, files, delegation |

Roles are defined once in `infra/buzz/roles/` (`<role>.role` = provider, model,
effort, Lab access, sleep, skills; `<role>.md` = the protocol) and replicated into each project
(OLD-023). The Security, UI/UX and Brainstorming roles go to sleep when inactive
(`buzz-acp --lazy-pool --idle-pool-sleep`) and wake up on a mention.

Each agent reacts only to mentions from the Owner and from the role that hands it
the work (`respond-to allowlist`). Handoffs contain the task ID, requirement, criteria and
evidence (SHA, commands, result). The Auditor's verdicts are those from
`docs/AI_WORKFLOW.md`: `SAFE TO MERGE`, `SAFE WITH FOLLOW-UPS`, `DO NOT MERGE`,
`NOT VERIFIABLE`. The full protocol is composed from `infra/buzz/roles/team-header.md` and `<role>.md` (`render_team.sh`). The "Claude Code (assistant)" identity of the working sessions is in the allowlist of all roles and writes to Buzz under its own name, not the Owner's.

For large projects, the Owner splits the work into phases of a few hours. Each phase
becomes a separate objective, with acceptance criteria.

## 4. Authentication and models

The Claude agents authenticate with an Anthropic API key (`ANTHROPIC_API_KEY`) or a Claude Code
token (`claude setup-token`), stored in `secrets/claude.env`. The Orchestrator logs Codex in with
a ChatGPT account via device code, with a separate `CODEX_HOME` per role and per runner.
Check the providers' terms for unattended use before choosing a subscription token. The provider of each role can be overridden per project
(`AGENT_PROVIDER` in `secrets/<role>.env`).

| Role | Model |
|---|---|
| Orchestrator | Codex, ChatGPT account (login `codex_login.sh orch`) |
| Developer | Claude Sonnet, effort high |
| Auditor | Claude Opus, effort medium |
| Security, Brainstorming | Claude Opus, effort high |
| UI/UX | Claude Sonnet, effort medium |

All agents on one account share its usage limits, so concurrency is the critical resource.

## 5. Security and isolation

- The agents run as `proja-runner`: no `docker` group, no GitHub token, no access
  to `ProjA_Projects`. Systemd adds `ProtectHome=yes`, `ProtectSystem=strict`,
  `PrivateTmp`, `NoNewPrivileges`.
- `buzz-acp` automatically approves the agents' permission requests. The real boundary
  is the Linux identity, not the agent's permission mode.
- All roles of a project share the project's runner (`proja-runner`, `projb-runner`, `projc-runner`,
  `projd-runner`). Auditor/Developer separation is procedural (`PLANNED`: a user per role).
- The Labs of the "read-only" roles (Orchestrator, Auditor, Security, Brainstorming) have their working
  files without write permission (`chmod a-w`, excluding `.git`), lifted and reapplied on every start.
  Tested on Brainstorming: `Permission denied`. It protects against accidental writes, it is not a
  sandbox. The units have `ProtectSystem=strict`, writes only to `/srv/agents/<project>`.
- Closed relay: Nostr NIP-42 authentication, mandatory membership, single owner.
  Reachable only on loopback and in the tailnet. **No `tailscale funnel`, no public port.**
- Secrets (Nostr keys, tokens, `.env`) live in `/home/owner/buzz-home/` (including
  `projects/<project>/`) and `/srv/agents/<project>/secrets/` (600/640). They are not versioned and not displayed.
- Commit, push, merge, deploy, real data and official export remain distinct authorizations
  of the Owner. Publishing branches goes through `scripts/publish_task_branch.sh`.
- Synthetic data only, until an explicit decision about real data.

## 6. Remote access and clients

The Buzz community is bound to **a single host**, and NIP-42 checks the URL.
All clients, including the agents, therefore use
`wss://relay-host.example.ts.net`. After the migration of 2026-10-07,
`ws://localhost:3000` no longer selects the community.

- Mac: Tailscale + Buzz Desktop → "Join a community" → the address above.
- Android: Tailscale + the Buzz app; pairing from Buzz Desktop → Settings → Mobile
  (QR + 6-digit SAS code). Pairing uses the separate `buzz-pair-relay` service,
  announced by the relay via `BUZZ_PAIRING_RELAY_URL=wss://…ts.net:8443`. Without it, the desktop
  tries `/pair` on the relay and gets 404.
- Buzz Desktop Linux does not run on RTX (Ubuntu 22.04, glibc 2.35 < 2.38).

## 7. Persistence and recovery

- The laptop is only a client. The relay and the agents run on RTX.
- The relay has `restart: unless-stopped`; the agents have systemd `Restart=on-failure`.
- Channel history persists in Postgres. After a restart, the agent rebuilds its
  context from the last 12 messages, and the turn in progress is lost.
- Backup: `migrate_relay_host.sh` does `pg_dump` + `.env` into
  `/home/owner/buzz-home/backups/`. Periodic backup is `PLANNED`.

## 8. Operation

| Action | Command |
|---|---|
| Relay status | `docker compose -p forja-buzz -f compose.yml -f compose.relay.yml ps` (in `~/buzz-home`) |
| Start / restart / stop an agent | `sudo systemctl restart buzz-agent-<project>@<role>.service` (passwordless for `owner`; projects: `proja`, `projb`, `projc`, `projd`; roles: `orch dev audit security ux brainstorm`) |
| Agent logs | `/srv/agents/<project>/logs/<role>.log` |
| New project / new roles | `sudo bash infra/buzz/agents/install_project.sh ...`, then `infra/buzz/agents/provision_project.sh ...` (see `infra/buzz/README.md`) |
| Claude token | `claude setup-token`, then `provision_project.sh --claude-from <project>` or `set_claude_token.sh` |
| Codex login | `sudo -u <runner> /opt/buzz-agents/codex_login.sh <orch\|audit>` |
| Change provider/model per role | `AGENT_PROVIDER` / `AGENT_MODEL` / `AGENT_EFFORT` in `/srv/agents/<project>/secrets/<role>.env` (kept on reprovisioning), then restart |

## 9. Known limitations

1. `!cancel` from chat does not stop the turn (upstream); workaround: systemd restart.
2. ~1 403 response per turn on `POST /events`, with no impact on messages.
3. Non-media files cannot be attached; documents are passed via the repository.
4. Buzz is v0.x and evolves quickly. Versions stay pinned, and upgrades are
   deliberate, with E1–E3 retested.
5. The Orchestrator applies a protocol through its prompt. There is no technically enforced task graph, budget or
   objective state.

## 10. Extension

Other RTX projects use the same relay, each with a private channel, its own runner
user (no Docker, no production data) and a local mirror, via
`infra/buzz/agents/install_project.sh`.

| Project | Status | Details |
|---|---|---|
| ProjA | `RUNNING` (migrated 2026-10-12 to the generic layout) | runner `proja-runner`, `/srv/agents/proja`, channel `ProjA` (formerly `proja-pilot`), pilot identities kept; the old `legacy-buzz-agent@*` units are disabled |
| ProjB | `RUNNING` | runner `projb-runner`, channel `ProjB`; objective PB-G0 → `SAFE WITH FOLLOW-UPS` |
| ProjC | `RUNNING`, not tested with an objective | runner `projc-runner`, channel `ProjC`, 3 repos (`ProjC` docs + planning, `projc-backend`, `projc-frontend`): the Lab has one clone per repo |
| ProjD | `RUNNING`, the only one tested on all roles | runner `projd-runner`, channel `ProjD` |

Each project also has a Buzz project (NIP-MP) linked to the channel. The unit template applies
the same network block to all projects; verified empirically only for ProjB.

## 11. Rollback

Stopping the agents (`systemctl stop buzz-agent-<project>@*`) and the `forja-buzz` stack does not
affect the repository. The Labs are standard Git clones. Work continues directly
with Claude Code or Codex. Channel history remains in the Postgres backup.
