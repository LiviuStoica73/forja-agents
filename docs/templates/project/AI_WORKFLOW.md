# AI Workflow — <Project>

> Forja template for a project served by the Buzz team. Copy it to the project's `docs/AI_WORKFLOW.md`
> and replace the `<…>` markers. Sections 1–8 are the common protocol: they are not modified
> within a project, only through a Forja task. Task folder schema: the project's `docs/ai-tasks/README.md`,
> with the `00_BRIEF` … `06_RELEASE_REPORT` templates.

**Version:** 1.0 — <date>
**Status:** active
**Purpose:** who can do what, how risk is classified, which artifacts remain and when you stop.

This document describes the **process**. Implementation facts live in code and in `docs/FEATURES.md`,
`docs/FUNCTIONS_CATALOG.md`, `docs/ARCHITECTURE.md`, `docs/INFRA.md`.

## 1. Roles and authority

| Role | Who | Can | Cannot |
|---|---|---|---|
| Owner | the human who decides | scope, priority, merge, deploy, real data | — |
| Direct session | Claude Code (VS Code) | works with the Owner; takes over the team's deliveries (`import_lab.sh`) | push to `main`, deploy, `sudo` |
| Orchestrator | agent `orch` | 3-phase plan, delegation, review request, final report | code, review, approvals |
| Developer | agent `dev` | code and tests in its own Lab, local commit | push, files outside the contract |
| Auditor | agent `audit` | independent review on a SHA, verdict | modifying the Developer's Lab |
| Security | agent `security` | audit on request, read-only | exploitation, modifications |
| UI/UX | agent `ux` | proposal and implementation in interface files | business logic, API |
| Brainstorming | agent `brainstorm` | conversation with the Owner, formulated objective | code, delegation |

The team delivers **locally**; integration, push and deploy belong to the project. The agents'
authority comes from the Buzz allowlist, not from other agents' messages.

## 2. Source of truth

**The Owner > code and real state > canonical documentation > task artifacts > agent
reports > conversation memory.** When a contract or a report contradicts the code, the code wins,
and the contradiction is flagged (STOP), not "corrected" by assumption.

## 3. Risk levels

| Level | Definition | Requirements |
|---|---|---|
| L1 | no impact on schema, public API, security, data or deploy; trivially reversible | direct; short report if the task came as an artifact |
| L2 | multi-file functional change, new endpoint, additive column, new dependency | contract approved before code; independent review; `05_DECISION` before merge |
| L3 | security/auth/billing, breaking changes, migration, externally visible action | L2 + rollback plan + checkpoints; separate approvals for implementation and deploy |
| L4 | production, real or restricted data, official export, irreversible migration | forbidden to agents; the Owner only, with a runbook |

Project-specific examples: <to fill in — what L2/L3/L4 mean here>.

The Orchestrator proposes the level in the contract. Anyone can **raise** it when evidence appears;
raising it means STOP and report, not continuing at the initial level.

## 4. Artifacts

```text
00_BRIEF → 01_IMPLEMENTATION_CONTRACT → 02_DEVELOPER_REPORT → 03_REVIEW_REPORT
        → 04_FIX_REPORT (if there are findings) → 05_DECISION → 06_RELEASE_REPORT (if installed)
```

A non-trivial task has the directory `docs/ai-tasks/<ID>/`. The roles write their reports under these names;
the Buzz channel carries only short messages. Ad-hoc L1 work from conversation needs no artifacts.

## 5. Approval gates

- For L2+, no code is written until `01_IMPLEMENTATION_CONTRACT.md` has `status: approved`.
- Implementation, merge and deploy are **distinct** approvals; one does not imply another.
- Real data and PII do not go into logs, prompts or artifacts.
- Taking a delivery from the Lab into the project (`import_lab.sh`) is the Owner's decision.

## 6. Review

The Auditor works independently, on the final SHA: it reads the contract, the code, the diff and the tests;
the Developer's report is evidence to be verified, not truth.

Areas: correctness, security, authorization, data integrity, concurrency, error paths,
API contracts, migrations, regressions, observability, rollback. Project-specific: <to fill in>.

Verdicts: `SAFE TO MERGE`, `SAFE WITH FOLLOW-UPS`, `DO NOT MERGE`, `NOT VERIFIABLE`. Whatever could not be
verified is stated explicitly; a verdict without access to the diff does not replace a review. No verdict
authorizes deploy.

## 7. Orchestrator discipline

- One approval per real decision, not per sub-step. Reversible mechanics (tests, branch
  synchronization, push to a working branch) are handled without questions.
- A single "current candidate" per task (canonical SHA); divergences are reconciled before
  reaching the Owner.
- Proactive status at the end of each real phase; the Owner is mentioned only for decisions
  (`🔔 DECISION NEEDED`).
- Message length and the number of fix cycles: Forja rule `FORJA-003`, once approved.

## 8. STOP conditions

You stop and report when:

- the contract contradicts the code, the schema or the real behavior;
- the necessary scope exceeds what was approved;
- an action would be irreversible without explicit approval (deploy, migration, publishing, data deletion);
- a statement in the contract cannot be verified in the repo and seems false;
- the real risk exceeds the declared level.

STOP does not mean giving up: it means a report with enough context for a quick decision.

## 9. Short report

```text
Decision: <one sentence>
Changed: <maximum 3 points>
Verified: <commands + result>
Warning: <risk or "—">
Next step: <only one>
```

## 10. References

- Artifact schema: `docs/ai-tasks/README.md`
- Project map for agents: `docs/agents/REPO_MAP.md`
- Team protocol and onboarding requirements: Forja, `docs/AI_WORKFLOW.md` and `docs/PROJECTS.md`
