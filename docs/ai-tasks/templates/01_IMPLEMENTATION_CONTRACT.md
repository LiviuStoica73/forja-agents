---
task_id:
date:
role: orchestrator
status: draft
branch:
commit:
scope_risk:
---

# Implementation Contract

## Exact scope

What changes — enumerated, not vaguely described. List of files/modules touched, if known
(otherwise: "The Developer identifies the exact files, respecting reuse from
FUNCTIONS_CATALOG.md").

## Out of scope (explicit)

What is NOT touched — as important as the positive scope.

## Success / acceptance criteria

Objectively verifiable conditions (tests that pass, endpoint that responds X, observable
behavior Y) — not "works well".

## Risk level and justification

L1/L2/L3 + why.

## Testing requirements

What must be run before the implementation is considered complete (focused tests, full
suite, specific manual checks).

## Backup/rollback plan (mandatory for L3)

How to revert if something goes wrong — code and data, separately.

## STOP conditions specific to this task

Any stop condition in addition to the generic ones in `AI_WORKFLOW.md` §7.

---

**The Developer does NOT edit this file.** If the contract contradicts the real code, the Developer
reports the contradiction (STOP) — it does not unilaterally modify the contract to fit.
