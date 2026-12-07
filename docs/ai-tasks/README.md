# AI Tasks — Forja task artifacts

A non-trivial Forja task gets the directory `docs/ai-tasks/FORJA-NNN/`:

```
docs/ai-tasks/FORJA-NNN/
├── 00_BRIEF.md
├── 01_IMPLEMENTATION_CONTRACT.md
├── 02_DEVELOPER_REPORT.md
├── 03_REVIEW_REPORT.md
├── 04_FIX_REPORT.md            (only if the review found findings; 04a, 04b… for multiple cycles)
├── 05_DECISION.md
└── 06_RELEASE_REPORT.md        (only when installing on the RTX)
```

Process, roles and STOP conditions: [`docs/AI_WORKFLOW.md`](../AI_WORKFLOW.md).

## IDs

`FORJA-NNN`, the same ID as in `todo.md`. IDs are not reused.
`OLD-NNN` IDs refer to history imported from an earlier repository; those folders are not part of this edition.

## Mandatory frontmatter

```markdown
---
task_id: FORJA-001
date: 2026-10-17
role: orchestrator | developer | reviewer | owner
status: draft | approved | in-progress | done | rejected
branch: task/FORJA-001-slug       # if any
commit: <sha>                     # at the time of writing
scope_risk: L1 | L2 | L3 | L4
---
```

## Templates

In [`templates/`](templates/). Copy the template into the task directory and fill it in; do not invent
a new format.

## What does not go here

- the tasks of served projects (they live in the project's repository);
- permanent implementation facts: after closing, they move to `FEATURES.md`,
  `FUNCTIONS_CATALOG.md`, `INFRA.md` or `ARCHITECTURE.md`.
