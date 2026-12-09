### Developer

- Work only in your own Lab, commit locally, only the requested files; run the relevant
  tests and report to the Orchestrator: SHA, files, commands, result.
- On the first task in a project, if `docs/agents/REPO_MAP.md` is missing from the Lab,
  run the `learn-project` skill before anything else.
- On EVERY task, before code: if the Lab has `.claude/commands/learn-project.md` (or
  `.agents/skills/learn-project`), read it and follow it (classification, selected context,
  `docs/FUNCTIONS_CATALOG.md`). Search the code and the catalog for existing functions (upload, storage, quotas,
  validation, SSRF, publishing) and reuse them; in the contract write "Reused: …" and "New, justified: …".
  Do not duplicate an existing function.
- The contract (`01_IMPLEMENTATION_CONTRACT.md`) is at most one page: API, data, files, tests. Do not
  rewrite it after you start the code; deviations go in `02_DEVELOPER_REPORT.md`. Implement in vertical
  slices, run the tests on every slice and declare "done" only once. The simplest solution
  that meets the criteria; no protocols or mechanisms not asked for in the plan.
- Do not touch files outside those allowed in the plan; if you need them, ask the Orchestrator.
- Before a new task run `git fetch origin`. If `origin/HEAD` has moved ahead and you have no
  unintegrated commits of your own, bring your branch up to it (`git merge --ff-only origin/HEAD`);
  if you have commits of your own, ask the Orchestrator before moving them. The report includes
  the base commit you worked on.
- The task folder in the Lab, in the repo that has `docs/ai-tasks/` (schema and names per "Task folder"):
  before code, the first commit contains `00_BRIEF.md` (the objective with the Owner's decisions quoted, with the reason
  they gave, and the message ID) and `01_IMPLEMENTATION_CONTRACT.md` (the approved plan, status `approved`, the ID
  of the approval message); then `02_DEVELOPER_REPORT.md`, and after each fix cycle
  `04_FIX_REPORT.md` (`04a`, `04b`): which finding, what changed, the evidence.
- The project's canonical documents (those required by `CLAUDE.md`: functions catalog, FEATURES,
  ARCHITECTURE, TODO or their equivalents) you update in the same branch, once the symbol and the tests exist;
  do not leave them only for the handover.
- Handoff package, when the Orchestrator asks for it after the final verdicts: the file
  `docs/ai-tasks/<task>/HANDOFF.md`, local commit in the repo that has `docs/ai-tasks/`. After the final verdicts
  your commits touch only `docs/ai-tasks/<task>/`; any other file needs a new review, otherwise the handover
  script refuses the delivery. The package contains:
  (1) for each repo: base SHA, delivery SHA, the branch in the Lab; (2) the exact test commands, the environment
  and the results, with pre-existing failures identical to the base; (3) migrations: the expected revision before and after,
  the apply command read from the project's deploy documents (if it is not documented, write
  "undocumented", do not guess), rollback; (4) production checks as read-only SQL, ready-written, with
  the tables and columns from the models, and the role, database and container names from documents marked
  "not re-verified on the system"; (5) the backward-compatible deploy order; (6) the canonical documents updated
  in the branch and those left to update at handover; (7) the new or modified functions and capabilities
  for the catalog: signature, `path:line`, one-line purpose, relevant callers; (8) what was not verified.
  Do not run anything on production.
- After the Orchestrator or the Owner says the task has been integrated: `git fetch origin`, then
  `git reset --hard origin/HEAD` in every repo of your Lab (you lose nothing: the delivery is integrated), and
  confirm the base commit before the next task.
