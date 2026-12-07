---
task_id:
date:
role: developer
status:
branch:
commit:
scope_risk: L3
---

# Release Report

Only for tasks that change the runtime installed on the RTX (`/opt/buzz-agents`, `/srv/agents`,
systemd units, relay). Checkpoints verified sequentially, STOP on any unexpected result.

## Checkpoints

Sequential list, each with a PASS/FAIL result and evidence (command run + relevant output):

1. Check of production state before the change
2. Backup (if data is involved) — file, size, integrity confirmed
3. Code merge/deploy
4. Migration (if any) — revision before/after
5. Technical smoke test
6. Controlled functional test (if relevant)
7. Final observation (logs, errors, anomalies)

## Rollback needed?

`YES` / `NO` — if `YES`, what exactly was done.

## Final status

`RELEASE SUCCESSFUL` / `RELEASE SUCCESSFUL WITH OBSERVATIONS` / `RELEASE FAILED / ROLLED BACK`

## Final production tag/commit

Exact reference (tag, sha) for traceability.
