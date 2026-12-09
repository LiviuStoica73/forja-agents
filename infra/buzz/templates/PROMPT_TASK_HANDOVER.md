# Mission: handover, verification and deploy of {{TASK}} (with approval gates)

## Context (you do not have it from anywhere else)

A team of Buzz agents (Orchestrator, Developer, UI/UX, Auditor, Security) implemented task **{{TASK}}**
on project `{{PROJECT}}`, in local Labs on RTX. The work is **local only**: the agents had no access to
production and did not push. Their final report (in the project's Buzz channel) asks the Owner to decide
on integration. Treat their reports and verdicts as hints, not as evidence: re-verify in the code and run the tests yourself
(project rule: the code wins). The task folder (contract, Developer report, handoff package
`HANDOFF.md`, `05_HANDOFF.md` for older tasks) is in `docs/ai-tasks/{{TASK}}/` on the Developer's branch;
read it, but do not rely on it without verification.

The commits were brought in as branches `buzz/{{TASK}}/<role>` (nothing was integrated, published or installed).
The situation:

{{TABLE}}

{{GATE}}

The gate above checked, from the signed messages in the Buzz thread, the plan approval and the reviewers' verdicts
on the exact SHAs. It does not check the content: step 1 remains mandatory.

{{FETCH}}
{{REPORTS}}

The "Unpublished on origin/{{BASE}}" column shows how many commits of your `{{BASE}}` branch are not yet on
origin: a `git push` publishes those too, not only the team's. A "DIVERGENT" branch cannot be integrated
without the Owner's decision (rebase or merge).

## Rules

- Every step marked **[GATE]** leaves this computer (production, push, migration, deploy): do it only after
  the Owner's explicit confirmation, in the conversation. Do not assume approval from this prompt.
- Production queries are read-only (session with `default_transaction_read_only = on`). Do not display secrets,
  keys or personal data; for organizations report id and name, not emails.
- Do not modify the agents' code without telling the Owner. If you find a problem, report it; do not fix it silently.
- Infrastructure documents can be wrong or outdated (the production database role has differed from the documents before). Verify role, database, container and path names on the real system before using them.
- Do not include in commits modified uncommitted files that do not belong to this task.
- The steps below are for a project with production, migrations and deploy. Whatever does not apply to your project
  (for example a desktop application without a server), declare explicitly as "N/A, because …"; do not skip it silently.

## Steps

**1. Independent verification (local).** Read the diffs (`git diff {{BASE}}...buzz/{{TASK}}/<role>`), especially in
the project's risk areas (authorization, payments, migrations, personal data). Run the test suites yourself and compare
with the base state; the pre-existing failures reported by the agents must be the same. Run the migrations up and down on a
local test database. If anything differs from the agents' report, stop and say so.

**2. Production checks, read-only [GATE].** Before any migration or deploy: the live versions (commits,
services), the current migration revision (it must chain to the new migration) and the queries required by the task, written as
ready-to-run SQL, adapted to the real schema and roles. Record the results in
`docs/ai-tasks/{{TASK}}/04_PRODUCTION_CHECKS.md`.

**3. How migrations and data are applied in production.** Read the procedure in the project's deploy documents and
confirm it on the system. Do not assume migrations run at startup (they have failed to run before). If the migration changes data, plan a backup of the affected tables beforehand.

**4. Deploy and rollback plan [GATE].** The order (usually backend → migration → frontend, with backward-compatible
code), the command for each step, the check after each step, rollback (including migration `downgrade`, from the new
image, before the old code), exactly what the push publishes (see the column above). Present the plan and wait for "Approved".

**5. Documentation (handover gate, before integration).** Documentation belongs to the project, not to the Buzz channel.
Read the project's schema (`docs/ai-tasks/README.md`, `docs/AI_WORKFLOW.md` or `CLAUDE.md`) and:
(a) put the reports above into `docs/ai-tasks/{{TASK}}/`, with the names from the schema (`03_REVIEW_REPORT.md`,
`03b_SECURITY_REPORT.md`, the `04*` fix reports), checking that they contain no secrets;
(b) from `05_DECISION_PROPOSAL.md` prepare `05_DECISION.md`, but only the Owner sets status `approved`, after deciding;
(c) update the canonical documents required by the project (functions catalog, FEATURES, ARCHITECTURE, TODO) starting from
the list of new or modified functions in `HANDOFF.md`, verifying each entry in the code, not copying it;
(d) commit the documentation together with the code. Do not integrate until it is done.

**6. Integration, push and deploy [GATE, one at a time].** Integration into `{{BASE}}` (fast-forward where possible), push,
then deploy according to the project's deploy documents. Do not `restart` when `up -d --build` is needed.

**7. After deploy.** Check the logs and a real flow; record in `docs/ai-tasks/{{TASK}}/` what was run and the result
(`06_RELEASE_REPORT.md` or the equivalent in the schema). If you found wrong documents or an unwritten procedure,
correct them or tell the Owner.

**8. Closing the loop.** Tell the Owner to run, from the Forja repo (`/home/owner/Forja`):
`infra/buzz/agents/refresh_mirrors.sh {{PROJECT}}` (brings what was integrated into the Labs) and, if the agents are idle,
restart them; then `infra/buzz/agents/measure_tokens.py` for the usage report. Without this step, the next objective
starts from old code.

## Response format
At each stage: what you did, the evidence, what comes next, what you are waiting for from the Owner. At the end: `Decision / Changed / Verified /
Warning / Next step`.
