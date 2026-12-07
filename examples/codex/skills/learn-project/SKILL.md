---
name: learn-project-forja
description: Selectively re-anchors the Forja context (roles, runtime scripts, RTX infrastructure) for implementation or review. Full mode only on explicit request.
---

# learn-project-forja

Load the minimum context for the task. Do not reread everything if you already have the information in the session.

## 1. Classify

- the area: roles/protocol, runtime scripts, installation/isolation, relay/network, project onboarding, backup;
- the risk L1–L4 (`docs/AI_WORKFLOW.md` §3);
- the affected projects (`proja`, `projb`, `projc`, `projd`, all);
- whether it touches the installed runtime (`/opt/buzz-agents`, `/srv/agents`, units).

## 2. Base context

```text
todo.md
docs/AI_WORKFLOW.md
docs/INFRA.md
```

## 3. Routing

| Area | Read |
|---|---|
| roles, protocol, skills | `infra/buzz/roles/team-header.md`, `infra/buzz/roles/<role>.{role,md}`, `docs/proposals/SLIM_PROTOCOL.md` |
| starting agents, Labs | `infra/buzz/agents/run_agent.sh`, `lab_sync.sh`, `docs/FUNCTIONS_CATALOG.md` |
| installation, isolation, sudoers | `infra/buzz/agents/install_project.sh`, `buzz-agent.service.tmpl`, `docs/INFRA.md` §3 |
| synchronization, handover of deliveries | `refresh_mirrors.sh`, `autosync.sh`, `import_lab.sh`, `infra/buzz/README.md` (handover) |
| relay, tailnet, mobile | `infra/buzz/README.md`, `infra/buzz/compose.relay.yml`, `docs/ARCHITECTURE.md` |
| new project / project requirements | `docs/PROJECTS.md` |
| chain efficiency | `docs/AI_WORKFLOW.md` §6 |

## 4. Real state

When the task touches the runtime, check before drawing conclusions:

```bash
systemctl list-units 'buzz-*' --no-legend
diff -r infra/buzz/roles /opt/buzz-agents/roles
infra/buzz/agents/buzz_activity.sh <project>
```

Do not read `secrets/`, `*.nsec`, `*.keypair`, `.env`.

## 5. `full` mode

Only on request: all the documents in `docs/README.md`, then `infra/buzz/` in full.

## 6. Confirmation

```text
Sufficient context: YES/NO
Area / projects: ...
Risk / touches runtime: ...
Gaps or contradictions: ...
```

