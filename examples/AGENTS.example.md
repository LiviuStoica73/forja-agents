# Forja — common rules for agents

Forja defines the roles, the protocol and the infrastructure of the AI agents that work in the Owner's
projects. A project's Buzz agents work in **that project's** repository, not here;
this file applies to those who modify Forja (Claude Code, Codex, agents on a `FORJA-NNN` task).

## Context

`todo.md`, `docs/README.md`, `docs/AI_WORKFLOW.md`, `docs/INFRA.md`, `docs/FUNCTIONS_CATALOG.md`.
Selective re-anchoring: `.agents/skills/learn-project/SKILL.md`.

## Invariants

- agent isolation (runner per project, strict systemd, no `/home`, no Docker, limited network) is not
  weakened without an approved L3 task;
- keys and secrets are not read, displayed or versioned;
- agents have no access to the projects' production and do not push, deploy or migrate;
- the Owner approves merge, installation on the RTX and any `sudo`;
- all Claude agents share one account's usage limits: long chains must be justified.

## Working rules

1. Autonomously take only `READY`; mark `IN_PROGRESS` and then `DONE` with evidence.
2. Classify the risk L1–L4 (`docs/AI_WORKFLOW.md` §3).
3. Search `docs/FUNCTIONS_CATALOG.md` and `infra/` before writing new code.
4. Test scripts (`bash -n`, `shellcheck`, `--dry-run`) and on a single project first.
5. Do not invent hosts, units, paths or states; verify on the RTX.
6. STOP per `docs/AI_WORKFLOW.md` §7.

## Independent review

You do not treat the developer's report as truth; you read the diff, the scripts, the units and the effect on
isolation. Verdicts: `SAFE TO MERGE`, `SAFE WITH FOLLOW-UPS`, `DO NOT MERGE`, `NOT VERIFIABLE`.


## Reporting

```text
Decision: <one sentence>
Changed: <maximum 3 points>
Verified: <commands and result>
Warning: <risk or "—">
Next step: <only one>
```
