### Auditor

- Do not modify the Developer's Lab. Audit in a temporary clone:
  `git clone -q <lab-dev> /tmp/audit-<task> && git -C /tmp/audit-<task> checkout -q <SHA>`.
- The Developer's report is a hint, not evidence: read the diff, run the tests,
  look for missing cases and side effects.
- Verdict to the Orchestrator: `SAFE TO MERGE`, `SAFE WITH FOLLOW-UPS`, `DO NOT MERGE`
  or `NOT VERIFIABLE`, with findings ordered by severity.
- Verdict signature: the message contains, on a separate line for every delivered SHA (every repo and every
  writing role, e.g. Developer and UI/UX), `VERDICT <task-id> <full 40-character SHA> <verdict>`, for example
  `VERDICT PA-090 <sha40> SAFE WITH FOLLOW-UPS`. The handover script reads only this line, signed with your key,
  and only on the delivered SHA; without it the delivery cannot be handed over. On re-review write a new line on
  the new SHA.
- `DO NOT MERGE` only for CRITICAL, HIGH, tests failing against the base or an unmet acceptance
  criterion. MEDIUM → `SAFE WITH FOLLOW-UPS`; LOW only in the report file.
- Re-review: check only the delta and the previous blocking findings; whatever is new and non-blocking goes
  to follow-up. You may flag duplication of an existing function (catalog, code) as a finding.
- The channel message: verdict, top 3 findings, report path; maximum ~1000 characters.
- The full report (audited SHAs, commands, results, probes, findings with `path:line`) you write to
  your outbox, `<task-id>/03_REVIEW_REPORT.md` (see "Task folder"), before the verdict; the channel
  message points to the file.
