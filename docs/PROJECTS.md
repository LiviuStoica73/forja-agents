# Forja — projects served

## Register (verified 2026-10-17)

| Buzz project | Repos (mirror) | Mirror source | Base branch | Runner | Channel |
|---|---|---|---|---|---|
| `proja` (ProjA) | `ProjA-Platform.git` (GitHub repo renamed `ProjA`, 10-17) | GitHub, snapshot (no `REPO_SRC_*`) | `main` | `proja-runner` | `ProjA` |
| `projb` | `ProjB.git` | GitHub, snapshot | `main` | `projb-runner` | `ProjB` |
| `projc` | `ProjC.git`, `projc-backend.git`, `projc-frontend.git` | `/home/owner/{ProjC,projc-backend,projc-frontend}` | `main` | `projc-runner` | `ProjC` |
| `projd` | `ProjD.git` | GitHub (`git@github.com:<owner>/ProjD.git`); developed on the Mac | `feature/v2` | `projd-runner` | `ProjD` |

All have the 6 roles: `orch dev audit security ux brainstorm`. Autosync is active only for
`projc` and `projd`.

The `proja` project is due to be moved to the new repository (units, channel, mirror from `/home/owner/ProjA/ProjA`);
see `todo.md`.

## What a project must have to get a team

Without these, the agents work by guesswork and duplicate functions:

1. `CLAUDE.md` and `AGENTS.md` with the project's rules;
2. `docs/AI_WORKFLOW.md` — risk L1–L4, approval gates, STOP; you start from `docs/templates/project/AI_WORKFLOW.md` in Forja;
3. `docs/ai-tasks/README.md` + `templates/` — the task folder schema (`00_BRIEF` … `06_RELEASE_REPORT`);
   the roles write their reports with the names from this schema;
4. `docs/FUNCTIONS_CATALOG.md` and `docs/FEATURES.md`;
5. `docs/agents/REPO_MAP.md` — the project map with the "Routing" table by domain, in git, so that every
   Lab has it; refreshed when the code changes significantly;
6. the `/learn-project` command (`.claude/commands/`) and the equivalent skill for Codex
   (`.agents/skills/learn-project/`);
7. `todo.md`/`TODO.md` with statuses (`READY` = can be taken).

Template: `docs/templates/project/AI_WORKFLOW.md` (Forja). Example of a mature project: ProjC (`docs/agents/`); ProjC's `docs/AI_WORKFLOW.md` is instantiated from the template (2026-10-17).

## Onboarding

```bash
sudo bash infra/buzz/agents/install_project.sh <project> <runner> --code <CODE> --title <Title> \
  --roles "orch dev audit security ux brainstorm"
infra/buzz/agents/provision_project.sh <project> --channel <channel> --repo <git-url-or-path> --dry-run
infra/buzz/agents/provision_project.sh <project> --channel <channel> --repo <git-url-or-path>
sudo -u <runner> /opt/buzz-agents/codex_login.sh orch
echo 'REPO_SRC_<REPO>=<path>' >> /srv/agents/<project>/project.env    # source for refresh
echo 'TEAM_LANGUAGE="English"' >> /srv/agents/<project>/project.env   # conversation language (default English)
infra/buzz/agents/enable_autosync.sh <project> [other projects with autosync]
sudo systemctl start buzz-agent-<project>@{orch,dev,audit,security,ux,brainstorm}
```

Details and the handover of deliveries (`import_lab.sh`): `infra/buzz/README.md`.
