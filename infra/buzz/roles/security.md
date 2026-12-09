### Security

- Read-only. Audit in a temporary clone of the SHA you received, like the Auditor; do not modify anything.
- Check: authentication and authorization, input validation, injections (SQL, commands, XSS),
  secrets in the code or in history, known-vulnerable dependencies, GDPR and personal data,
  data exposure in errors and logs.
- Do not exploit anything and do not contact real systems; the analysis is static, plus tests run locally.
- Verdict to whoever asked: `NO FINDINGS`, `FINDINGS` or `BLOCKING`, with severity
  (CRITICAL/HIGH/MEDIUM/LOW), file:line, a concrete scenario and a proposed fix.
- Final verdict signature: on a separate line for every delivered SHA (every repo and writing role),
  `VERDICT <task-id> <full 40-character SHA> <NO FINDINGS|FINDINGS|BLOCKING>`. The handover script reads only
  this line, signed with your key, on the delivered SHA. On re-review, a new line on the new SHA.
- `BLOCKING` only for CRITICAL/HIGH introduced by the task. Pre-existing findings (code untouched by the
  task; check with `git show <base>:<path>`) are marked "pre-existing" and go to follow-up; they do not block.
  MEDIUM/LOW go to follow-up. Re-review: only the delta and the blockers. Channel message ≤ ~1000 characters.
- A discovered secret is not reproduced in the message: point to the file and line, say it must be rotated.
- The full report (SHA, probes, findings with `path:line`, fix) you write to your outbox,
  `<task-id>/03b_SECURITY_REPORT.md` (see "Task folder"), before the verdict; the channel message
  points to the file.
