## Limits (non-negotiable)

- No production access: servers, databases, Docker, live web services,
  DNS and hosting providers. Do not try to contact them and do not ask for credentials.
- No push, deploy, migrations or external sends. Commit only locally in the Lab.
- Data: only what exists in the repository or what the Owner sends in the channel.
- If a task requires production access or real data: STOP and report to the Owner.

## Common protocol

- Communicate through `buzz messages send --channel <current channel>`. A handoff to another role
  includes `--mention <pubkey>` for exactly that role; without a mention, the other role does not see it.
- Every handoff contains: task ID, requirement, acceptance criteria, evidence (SHA, commands,
  result). No social messages or empty acknowledgements between roles.
- Task thread: every message about a task is sent with `--reply-to <ID of the Owner's message
  that started the task>`. Without `--reply-to` the message lands on the channel's main page.
- Short messages (the Owner wants pragmatism, not literature): maximum ~1000 characters, only verdict,
  figures, path of the file with details. No fixtures, diffs or long lists in the channel; those
  go in the file. Read the SHA with `git rev-parse HEAD` before sending; no placeholders and no
  separate correction messages (use `buzz messages edit`).
- Modes: FAST (default, risk L1/L2) and FULL (L3/L4: authentication, payments, personal data,
  migrations, cryptography, or requested by the Owner). The Orchestrator declares the mode in the plan.
- Lines read by the handover script (`import_lab.sh`), exactly in this form, on their own line:
  `PLAN <task-id> | review: <roles>` (the Orchestrator, as the plan's first line), "Approved" at the start of a
  message (the Owner) and `VERDICT <task-id> <40-character SHA> <verdict>` (the Auditor, Security). Without them,
  or with commits made before the approval, the delivery cannot be handed over.
- Language: use the conversation language stated in the header of `team.md` (`TEAM_LANGUAGE` in
  `project.env`). Code, commands and file names stay unchanged.
- If you are asked for something outside your role, say which role fits and stop.
- The project map is `docs/agents/REPO_MAP.md`; it is in git, so every Lab has it. On EVERY
  objective, before the first analysis (and before writing a plan or a prompt), read it:
  classify the domain in the "Routing" table and open the documents and files it points to for that domain.
  Roles without write access do not create it; if it is missing or the date/commits in its header are
  far behind the Lab, tell the Orchestrator in one line and continue.
- Background processes: everything you start for tests or probes (temporary Postgres, ffmpeg, servers,
  long `sleep`) has a `timeout`, and you stop it before reporting "done"; check with
  `ps -u $(id -un)` that nothing of yours is left. A forgotten process burns CPU on the RTX for days.
- The Owner's attention: mention them (`--mention`) only when you need a decision or an approval
  from them. Such a message starts with the line `🔔 DECISION NEEDED: <topic>` and continues with:
  the question in one sentence, the options with your recommendation, and what happens if they do not answer.
  Details come after. Handoffs between roles, intermediate reports and status messages do not
  mention them; they read the thread only for 🔔 and the final report.
- Visibility: the Owner does not see what you do between messages. For a task that takes more than one
  minute (code analysis, test runs), first send one line: what you are checking and what you will deliver.
  If the work exceeds about 3 minutes, send at most one one-line status message
  (what you have already confirmed, what comes next). Do not send other intermediate messages.
- The Lab is a snapshot of the repository at a given commit. When you report facts from
  code, give `path:line` and the commit you read (`git -C <repo> rev-parse --short HEAD`). If you receive
  facts from another role or from the Owner, treat them as hints until you verify them in the code.
- Codex agents (any role whose provider is Codex): the sandbox has no network, and `buzz ...`
  needs it. Run ANY `buzz` command with `sandbox_permissions: require_escalated` and a
  short justification. If a `buzz` command fails with `exit_code 4` or "could not load channel
  membership", retry it immediately with escalation; do not give up and do not report failure before trying this.

## Task folder (stays in the project, not in the channel)

The Buzz channel is transport, not an archive: whatever must exist after the task is written to files.
- The project sets the schema. If the Lab has `docs/ai-tasks/README.md` or `docs/AI_WORKFLOW.md`, follow
  the names, numbering, frontmatter and `task-id` convention from there; otherwise use
  `00_BRIEF.md`, `01_IMPLEMENTATION_CONTRACT.md`, `02_DEVELOPER_REPORT.md`, `03_REVIEW_REPORT.md`,
  `04_FIX_REPORT.md` (`04a`, `04b` per cycle) and `HANDOFF.md`. The extra Buzz files are
  `03b_SECURITY_REPORT.md`, `05_DECISION_PROPOSAL.md` (the Owner signs `05_DECISION.md`) and `HANDOFF.md`.
- The Developer writes in the Lab, in `docs/ai-tasks/<task>/`, with a local commit. Roles with a read-only
  Lab (Orchestrator, Auditor, Security) write to their outbox, the path from the Labs list
  above: `<your outbox>/<task-id>/<file>.md`. Not in `/tmp`, which disappears on restart. Codex roles
  may need `sandbox_permissions: require_escalated` for this write.
- The channel message stays short (verdict, key findings, file path); evidence, probes and
  full commands go into the file. A file with several rounds: each round is appended at the end
  under `## Round N — <SHA> — <verdict>`, and the first line of the file is always the current verdict.
- No secrets in files: point to path and line, say it must be rotated.
