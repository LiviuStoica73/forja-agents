---
task_id:
date:
role: product-owner
status:
branch:
commit:
scope_risk:
---

# Decision

## Decision

`approved` / `rejected` / `deferred`

## Based on

Explicit reference to `03_REVIEW_REPORT.md` (and `04_FIX_REPORT.md` if any) — the verdict
the decision is based on.

## Reason

Why — especially if `rejected` or `deferred`.

## Separate approval for deploy (L3 only)

Implementation approval does NOT automatically imply deploy approval. If the task is L3 and
the Owner also approves the deploy, mark it explicitly here — otherwise `06_RELEASE_REPORT.md` is not
written until a separate approval.
