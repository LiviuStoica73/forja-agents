# "Slim" protocol for the Buzz chain — DRAFT (2026-10-15)

**Status:** proposal (draft of 2026-10-15). Since then, parts of it (FAST/FULL modes, the severity
threshold, the fix-cycle limit, short messages) were applied to the roles in `infra/buzz/roles/`;
the rest awaits the Owner's decision.
**Why:** the ProjC `insert-media` run (2026-10-15): 239 messages, ~533k characters, first backend code after ~5h40m,
12 decision requests, 5 × `DO NOT MERGE` (MEDIUMs), 4+1 fix cycles, no delivery by 16:54.
Causes in the protocol: contract before code (`dev.md`), review at every intermediate SHA (`orch.md` item 2),
no severity threshold (`audit.md`), handoffs between Labs via the Orchestrator, no message limit.

## Principles

1. **The smallest objective that fulfills the purpose.** Phase 2 contains "MVP" and "Deferred (follow-up)". If the Owner
   widens the scope, the Orchestrator states in one line what it adds in effort and risk, then continues.
2. **Code before ceremony.** The contract is one page (API, data, files, tests), the first commit, with no re-review.
   Later changes appear in the Developer's report, not as new versions of the contract.
3. **A single review point.** Auditor and Security run in parallel, on the final SHA declared "done".
   No intermediate review, except for a CRITICAL risk that the Developer flags on its own.
4. **Severity threshold.** `DO NOT MERGE` / `BLOCKING` only for CRITICAL, HIGH, failed tests or an unmet acceptance
   criterion. MEDIUM → `SAFE WITH FOLLOW-UPS` (goes into the follow-up list in the final report).
   LOW → a note in the report file, not in the channel.
5. **Limited fixing.** One cycle for blockers. The re-review checks only the delta and the blockers; anything new and not
   blocking goes to follow-up. A second cycle only for remaining blockers.
6. **No relay.** UI/UX and the Developer can take over commits limited to UI files directly, without per-SHA
   authorization from the Orchestrator. The Orchestrator checks the SHAs only once, at the end.
7. **Short messages.** Maximum ~1,200 characters in the channel; the rest in the file in the outbox/Lab. No fixtures
   or diffs are posted in the channel. The SHA is read with `git rev-parse HEAD` before sending; no placeholders are sent and
   no separate corrections are posted (`buzz messages edit` is used).
8. **Owner.** Decisions grouped in a single 🔔, with a default. For L1/L2, if the Owner does not answer within 30 min,
   the Orchestrator executes the recommendation (not for anything irreversible, production, real data). To "how are we doing?" /
   "what do I have to approve?" it answers in at most 5 lines from the status note.
9. **Budget.** The plan declares a time target. At 50% the Orchestrator reports one line; when exceeded it asks for a decision:
   cut the scope or extend.

## Modes

- **FAST** (default, risk L1/L2): the rules above.
- **FULL** (L3/L4: authentication, payments, personal data, migrations, cryptography, or requested by the Owner): more
  detailed contract, UI/UX before implementation if it changes the interface, intermediate review allowed, 2 cycles.
  The Orchestrator classifies in the plan; the Owner can change it.

## Concrete changes to roles (to apply after approval)

**`orch.md`**
- Item 1, Phase 2: add `MVP`, `Deferred (follow-up)`, `Mode: FAST|FULL`, `Time target`.
- Item 2: replace "when you receive a SHA, request review" with "when the Developer declares «done», request review in
  parallel from the Auditor and Security, on the final SHA; intermediate review only in FULL mode".
  The UI/UX condition: "proposal first" only if it introduces a new visual pattern or if the Owner requests it.
- Item 3: "maximum 1 fix cycle (FAST), 2 (FULL); only for blockers".
- Item 4: add "default after 30 min for L1/L2" and "short answer to status questions".
- Remove the double 8/9 numbering at the end.

**`dev.md`**
- "before code, the first commit contains `00_BRIEF.md` and `01_IMPLEMENTATION_CONTRACT.md`" → "the contract is at
  most one page; you do not rewrite it after you start coding, you note deviations in `02_DEVELOPER_REPORT.md`".
- Add "you implement in vertical slices and run the tests at every slice; you declare «done» only once".
- Add "you take over UI/UX commits limited to interface files directly, without per-SHA authorization".

**`audit.md`**
- Add the threshold from principle 4 and the re-review rule from principle 5 (delta + blockers; the rest → follow-up).
- Channel message ≤ 1,200 characters: verdict, first 3 findings, report path. Fixtures and evidence stay in the outbox.

**`security.md`**
- The same severity threshold; `BLOCKING` only for CRITICAL/HIGH. Pre-existing findings (in code not touched by
  the task) are marked "pre-existing" and go to follow-up; they do not block delivery.

**`ux.md`**
- The proposal is optional in FAST mode; if present, ≤ 15 lines.

**`team-header.md`**
- Add rule 7 (short messages, no placeholders) to "Common protocol".
- Add: "Any message about a task is sent with `--reply-to <ID of the root message of the task thread>`
  (the Owner's message that started the task). Without `--reply-to`, the message appears on the channel's main page."
  Today no file in `roles/` mentions `--reply-to`; threading depends on the agent's memory
  (2026-10-15: 1 Developer message out of 40, 09:31 UTC, ended up outside the thread).

## How we measure

On a small task of the same type we compare: time to first code, total time, messages and characters in the channel (counting
script over the channel thread), number of cycles, what the final review found and what went to follow-up.
`infra/buzz/agents/measure_tokens.py` can give token consumption per agent. Target: under 2h and under 60 messages on a
task the size of `insert-media` reduced to MVP.

## Unverified

- Whether `render_team.sh` and `run_agent.sh` accept a second set of rules (FAST/FULL mode) or the roles are edited
  directly. The simple option: edit the roles and rerun `render_team.sh` + restart (the Owner's steps).
- Whether the outage of 2026-10-15 (Codex "Internal error -32603", 10:20–11:49 UTC on the Orchestrator and Auditor) is due to OpenAI,
  the account usage limit or an expired account. The logs show the error, not the cause.
