---
task_id:
date:
role: reviewer
status:
branch:
commit:
scope_risk:
---

# Review Report (Auditor — independent adversarial review)

The Developer Report is treated as evidence, not as truth. This review independently re-verifies
the contract, the code and the diff.

## Verdict

`SAFE TO MERGE` / `SAFE WITH FOLLOW-UPS` / `DO NOT MERGE` / `NOT VERIFIABLE`

## Areas checked

- [ ] Behavioral correctness
- [ ] Security (injection, auth bypass, exposed secrets)
- [ ] Isolation: runner, Lab, systemd permissions, allowlist, secrets
- [ ] Authorization
- [ ] Data integrity
- [ ] Concurrency / idempotency
- [ ] Fallbacks and error paths
- [ ] API contracts (breaking changes)
- [ ] Migrations (reversibility, locks, backfill)
- [ ] Backward compatibility
- [ ] Regressions
- [ ] Observability
- [ ] Deploy and rollback risk

## Findings

Per finding: severity (CRITICAL/HIGH/MEDIUM/LOW), file+line, concrete failure scenario,
recommendation.

## What was NOT verified / limits of this review

Explicit transparency about what remained uncovered (e.g. no staging environment, no real
test data).
