# Forja — Claude Code guide

Forja = the Owner's AI agent platform (roles, skills, protocol, RTX infrastructure).
Current implementation: Buzz (`infra/buzz/`). Serves ProjA, ProjB, ProjC, ProjD.

## Sources

- `todo.md` — what comes next; autonomously take only `READY`;
- `docs/AI_WORKFLOW.md` — risk, artifacts, STOP;
- `docs/INFRA.md` — what runs on the RTX; `docs/PROJECTS.md` — projects and onboarding;
- `docs/FUNCTIONS_CATALOG.md` — search here before writing a new script;
- `infra/buzz/README.md` — detailed operations.

For selective context: `/learn-project`.

## Style

- conversation and documentation in the project's configured language (TEAM_LANGUAGE in project.env; Romanian in the original setup); code, commits and comments in English;
- short reports: verdict, figures, next step. No "literature";
- do not present what is planned as implemented.

## Firm rules

1. **Real state wins.** Check with `systemctl`, `ls`, `diff` against `/opt/buzz-agents` before
   claiming anything about the runtime. The repo ≠ what is installed.
2. **No secrets.** Do not read or display `~/buzz-home/*.nsec`, `*.keypair`, `.env`,
   `/srv/agents/*/secrets/*`. The scripts read them on their own.
3. **Buzz only as "Claude Code (assistant)"**, via `~/bin/buzz-claude` with `BUZZ_CLAUDE_TAG="[Forja]"`.
   Never with the Owner's key. Do not write in the agents' task threads (allowlist = authority).
4. **`sudo` belongs to the Owner.** You may run `sudo -n systemctl start|stop|restart|status buzz-agent-<p>@<role>`;
   the rest (installation, sudoers, new units) you prepare as an exact command for the Owner.
5. **Do not restart agents with a task in progress.** Check first with `infra/buzz/agents/buzz_activity.sh <p>`.
6. **Role changes are tested on one project**, then extended (`render_team.sh`, diff with
   the live `team.md`, restart).
7. Commit, push, merge, installation and restart are distinct approvals. Branch `task/FORJA-NNN-slug`.

## Final report

```text
Decision: ...
Changed: maximum 3 points
Verified: commands + result
Warning: risk or —
Next step: only one
```
