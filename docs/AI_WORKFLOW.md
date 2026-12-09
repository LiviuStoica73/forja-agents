# AI Workflow — Forja

**Version:** 1.0 — 2026-10-17
**Status:** active
**Purpose:** how work is done *on* Forja (`FORJA-NNN` tasks) and what protocol Forja offers
the projects it serves.

This document is the source of truth for **process**. Implementation facts live in code
(`infra/`), in `docs/FEATURES.md`, `docs/FUNCTIONS_CATALOG.md`, `docs/INFRA.md` and in
the real state of the RTX (systemd units, `/opt/buzz-agents`, `/srv/agents`).

## 1. Two levels

| Level | What it is | Where it is documented |
|---|---|---|
| **Forja as a project** | changes to roles, scripts, RTX infrastructure, protocol | `todo.md`, `docs/ai-tasks/FORJA-NNN/` |
| **Forja as a service** | the agent team working in a project (ProjA, ProjC…) | in that project: `docs/ai-tasks/<task>/`, per its own `AI_WORKFLOW.md` |

A project's task is not documented in Forja. Forja receives only the lessons that change
roles or protocol.

## 2. Roles and authority

| Role | Who | Authority | Cannot |
|---|---|---|---|
| Owner | the human who decides | decides scope, priority, merge, installation on the RTX, real data, deploy | — |
| Direct session | Claude Code (VS Code on the RTX) | implements and verifies Forja tasks; takes over the team's deliveries into projects | `sudo`, push to `main`, writing to Buzz with the Owner's key |
| Orchestrator | Buzz agent (`orch`) | plan, delegation, review request, final report | code, review, approvals on the Owner's behalf |
| Developer | Buzz agent (`dev`) | code and tests in its own Lab, local commit | push, files outside the contract |
| Auditor | Buzz agent (`audit`) | independent review on a SHA, verdict | modifying the Developer's Lab |
| Security | Buzz agent (`security`) | security audit on request, read-only | exploitation, modifications |
| UI/UX | Buzz agent (`ux`) | proposal and implementation in interface files | business logic, API |
| Brainstorming | Buzz agent (`brainstorm`) | conversation with the Owner, formulated objective | code, delegation |

The executable role definitions are in `infra/buzz/roles/` (`<role>.role` = provider, model,
access; `<role>.md` = protocol). Changing a role is a Forja task.

Hierarchy: **the Owner > real state (code, units, installed files) > canonical documentation >
task artifacts > agent reports > conversation memory.**

## 3. Risk levels

| Level | Forja examples | Requirements |
|---|---|---|
| L1 | documentation, role text with no effect on permissions, new read-only script | direct, focused verification |
| L2 | change to the roles' protocol, new script that writes to `/srv/agents`, new model/provider | brief + short contract, independent review, test on one project before the rest |
| L3 | isolation (systemd, users, sudoers, Lab permissions), allowlists, keys, relay, network/tailnet, any `sudo` | L2 + rollback plan + separate approval for installation |
| L4 | actions in the production of a served project, real data, deletion of Buzz volumes/history | forbidden to agents; the Owner only, with a runbook |

Any participant can raise the level when evidence appears; raising it means STOP and report.

## 4. Task artifacts

A non-trivial Forja task has the directory `docs/ai-tasks/FORJA-NNN/`:

```
00_BRIEF.md                  intent, context, desired outcome
01_IMPLEMENTATION_CONTRACT.md scope, files, risk, criteria, rollback
02_DEVELOPER_REPORT.md       what changed, evidence
03_REVIEW_REPORT.md          independent review, verdict
04_FIX_REPORT.md             fixes (if any)
05_DECISION.md               the Owner's decision
06_RELEASE_REPORT.md         installation on the RTX (if any)
```

Templates and frontmatter: `docs/ai-tasks/README.md`. Ad-hoc L1 work from conversation needs no artifacts.
`OLD-NNN` IDs refer to imported history (not part of this edition); they are not renumbered.

## 5. The lifecycle of a Forja task

1. entry in `todo.md` (status `READY` or the Owner's explicit request); mark `IN_PROGRESS`;
2. risk classification; brief/contract for L2+;
3. work on a branch (`task/FORJA-NNN-slug`), not on `main`;
4. tests: `bash -n`/`shellcheck` on scripts, `--dry-run` where available, `pytest` for Python;
5. for scripts that touch the runtime: test on **one** project, then on the rest;
6. independent review (separate session or a project's Auditor) on the final SHA;
7. PR → merge by the Owner (`scripts/merge_pr.sh`);
8. **separate installation** (the Owner's step, with `sudo`): `install_project.sh`, `render_team.sh`,
   restarting the units; recorded in `06_RELEASE_REPORT.md`;
9. `todo.md` → `DONE` with evidence (PR, SHA, restarted units).

Git/merge does not mean installation: `/opt/buzz-agents` runs whatever was last copied.

## 6. The protocol offered to projects

The standard chain: the Owner → Orchestrator (3-phase plan: discussion → plan → "Approved" → execution) →
Developer → Auditor (+ Security at L3) → final report → handover into the project
(`import_lab.sh`, `infra/buzz/templates/PROMPT_TASK_HANDOVER.md`).

The chain's gates do not depend on prompts alone: `import_lab.sh` refuses the handover without the Owner's
signed approval of the current plan, with commits made before it, or without a passing verdict from every
reviewer in the plan on the exact SHA (`handover_gate.py`; details in `infra/buzz/README.md`).

Common rules, valid in any project (full source: `infra/buzz/roles/team-header.md`):

- the team delivers locally; integration, push and deploy belong to the project;
- the task folder is written to files, using the project's schema; the channel carries only short messages;
- the Owner is mentioned only for decisions (`🔔 DECISION NEEDED`);
- every role reads the project map (`docs/agents/REPO_MAP.md`) for every objective;
- the Developer uses the project's `/learn-project` and `FUNCTIONS_CATALOG.md`, so as to
  reuse existing functions.

The requirements a project must meet in order to receive a team are in
`docs/PROJECTS.md`.

### Lessons that shape the protocol

The ProjC `insert-media` run (2026-10-15): 7 h, 239 messages, not mergeable, code ~3× larger
than needed. The "slim" proposal (`docs/proposals/SLIM_PROTOCOL.md`): implementation before
ceremony, a single review on the final SHA, only HIGH/CRITICAL blocks, at most one fix cycle,
messages ≤ ~1,200 characters. The modes, the severity threshold and the fix-cycle limit are
already in the roles; the rest awaits decision `FORJA-003`.

All Claude agents and the Owner's direct sessions on the same account share **the same**
usage limits. A long chain consumes the budget for direct work.

## 7. STOP conditions

You stop and report when:

- the documentation contradicts the real state on the RTX (unit, installed file, permissions);
- a change would weaken isolation (systemd, runner, allowlist, Lab permissions, network);
- an action requires `sudo`, reading a key or a file from `secrets/`;
- an action would stop or restart agents that have a task in progress;
- you would send a message in Buzz under an identity other than "Claude Code (assistant)" (`~/bin/buzz-claude`);
- the real risk is higher than the declared one.

## 8. Short report

```text
Decision: <one sentence>
Changed: <maximum 3 points>
Verified: <commands + result>
Warning: <risk or "—">
Next step: <only one>
```

Review verdicts: `SAFE TO MERGE`, `SAFE WITH FOLLOW-UPS`, `DO NOT MERGE`, `NOT VERIFIABLE`.
None of them authorizes installation on the RTX.
