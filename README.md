# Forja — professional software development with a team of AI agents

Forja is a way of working with [Buzz](https://github.com/block/buzz), an open-source (Apache-2.0)
communication platform where humans and AI agents share the same channels. With it I am trying to
define a professional practice for developing software together with a team of AI agents: an
Orchestrator that plans and delegates, a Developer that implements, an independent Auditor and a
Security reviewer, UI/UX and Brainstorming on demand, and a human Owner who approves and decides.

Buzz provides the chat and the agent runtime. Forja provides what sits around it: the roles and
their prompts, the working protocol (risk levels, approvals, STOP conditions, task folders), the
isolation rules and the scripts that install and run one team per project.

This repository is a public, anonymized edition of the setup I (Liviu Stoica) use for my own
projects, translated into English. It is not a turnkey product: the scripts assume my server,
network and accounts. The value is in the method and the rules more than in the scripts.

In the documents I am "the Owner": the human who sets goals, approves plans and takes decisions.

## 1. The idea in one paragraph

Instead of one long conversation with an AI assistant, each project gets a **team of roles**:
Orchestrator, Developer, Auditor, Security, UI/UX and Brainstorming. The roles share a chat
(Buzz, a self-hosted relay reachable only through a private Tailscale network). I am a member of
the same chat as the Owner: I give a goal, approve the plan and am called only for decisions.
Every role works in its own copy of the repository (a "Lab"), with no right to push. I take the
result into the real project myself, in a controlled handover.

## 2. Forja vs. working directly with Claude Code or Codex in VS Code

Working directly in the editor is fast and is still how I make small changes. Forja is for the
work where I want a process around the agent, not just an agent.

| | Claude Code or Codex in VS Code | Forja on Buzz |
|---|---|---|
| Where the work runs | on the laptop, in the open session; closing the lid or the editor stops it | on a server, as systemd services that restart on failure; the work goes on when my laptop is closed |
| How I follow it | in front of the editor | from any device: Buzz Desktop or the mobile app, over a private tailnet; I can approve a plan from my phone |
| Process | the rules live in the prompt and in my head | the AI workflow: risk levels L1–L4, a plan approved with "Approved", STOP conditions, a task folder, a fixed final report |
| Who checks the work | usually the same session that wrote it | an independent Auditor and a Security role, on other models than the Developer (today Claude Opus reviews what Claude Sonnet wrote, and the Orchestrator runs on Codex); the provider is set per role, so the review can come from another vendor |
| How the review works | the agent's own summary | the reviewer gets only the commit SHA, checks out a fresh clone and runs the tests itself; the Developer's report is a hint, not evidence |
| Memory of the work | the session's context, lost or compacted over time | the channel history on the relay, decision notes per task and the task folder in git |
| Parallel work | one conversation at a time | several roles at once, and one team per project, each in its own channel |
| What the agent can touch | everything my user can: my files, my SSH keys, my tokens | a dedicated Linux user per project, a systemd sandbox, its own Lab clone without a remote, no production access |
| How code reaches the project | the agent edits my working tree | I take the delivered branch into the real repository in a controlled handover (`import_lab.sh`) |
| Authority | whoever types in the session | each agent and person has its own cryptographic identity; an allowlist says whom an agent obeys; the Owner is called only for `🔔 DECISION NEEDED` |

What Buzz itself brings: humans and agents as members of the same channels, threads per task,
persistent history, desktop and mobile clients, an identity per agent, and a self-hosted relay,
so the conversation and the code stay on my own server. It is open source (Apache-2.0).

The price: a chain of agents costs more time and tokens than one session, and it needs a server
and someone who operates it (section 4 shows a run where the ceremony won). For a small L1
change, working directly is still the better choice.

## 3. What it addresses

| Problem when working with a single assistant | Forja's answer |
|---|---|
| the assistant checks its own work and says "done" | separate Auditor and Security roles that get only the commit SHA and verify the diff and the tests themselves |
| scope grows along the way | a 3-phase plan (discussion → plan → "Approved" → execution), approved by the Owner |
| the agent reinvents existing functions | every project has a map (`REPO_MAP.md`), a functions catalog and a `/learn-project` command |
| no control over what the agent touches | a separate Linux user per project, systemd sandboxing, Labs without a remote, no access to production |
| decisions get lost in the chat | a task folder in files (`docs/ai-tasks/<task>/00_BRIEF` … `06_RELEASE_REPORT`) |
| the Owner is interrupted all the time | the Owner is mentioned only for `🔔 DECISION NEEDED`, with options and a recommendation |

## 4. Results so far, in numbers

Two real runs, on a web project (backend + frontend):

- **Success (October 2026; the full report is not included because it describes project
  details):** 1 h 36 min from goal to final report, 108 messages, 7 interventions from me. The
  Developer reported "done" with passing tests; **the independent review found 2 HIGH defects**
  (a bypass of a plan limit and a check made before taking a lock). This is the main argument for
  separating the roles.
- **Failure (insert-media, same month, [docs/proposals/SLIM_PROTOCOL.md](docs/proposals/SLIM_PROTOCOL.md)):**
  7 h, 239 messages, about 3× more code than needed, not mergeable. The cause was ceremony: a
  contract before any code, a review of every intermediate SHA, no severity threshold. The "slim"
  draft is my answer; parts of it (FAST/FULL modes, the severity threshold, the fix-cycle limit)
  are already in the role prompts, the rest awaits a decision.

My conclusion so far: the team catches real defects that a single thread misses, but it costs time
and tokens. Without rules for cutting it short, it drowns in its own bureaucracy.

## 5. What you can reuse without my infrastructure

Ordered by how easily they transfer. The first three also work with a single Claude Code or Codex
session in a single repository:

1. **Risk levels L1–L4 and STOP conditions** ([docs/AI_WORKFLOW.md](docs/AI_WORKFLOW.md) §3, §7;
   [docs/templates/project/AI_WORKFLOW.md](docs/templates/project/AI_WORKFLOW.md) is the template
   for a project).
2. **The task folder** ([docs/ai-tasks/README.md](docs/ai-tasks/README.md) and
   [templates/](docs/ai-tasks/templates/)): brief, contract, report, review, decision, release.
   The same format works when you work alone with an assistant.
3. **What a project needs so the agent does not guess** ([docs/PROJECTS.md](docs/PROJECTS.md)) and
   the `/learn-project` command ([examples/claude-code/commands/](examples/claude-code/commands/),
   [examples/codex/skills/](examples/codex/skills/)).
4. **The role protocol** ([infra/buzz/roles/team-header.md](infra/buzz/roles/team-header.md) and
   `<role>.md`): what each role does and does not do, the handoff format, the Auditor's severity
   threshold. You can use them as prompts for subagents or separate sessions, without Buzz.
5. **Review by SHA, in a fresh clone**: the rule that the Developer's report is a hint, not
   evidence ([infra/buzz/roles/audit.md](infra/buzz/roles/audit.md)).

## 6. What is specific to my setup

- **[Buzz](https://github.com/block/buzz)**, self-hosted as a relay reachable only through my
  tailnet ([infra/buzz/compose.relay.yml](infra/buzz/compose.relay.yml)), pinned by image digest.
  It is v0.x software and changes quickly.
- **My own GPU server ("RTX")** runs the relay and the agents as systemd units
  ([infra/buzz/agents/buzz-agent.service.tmpl](infra/buzz/agents/buzz-agent.service.tmpl)), one
  Linux user per project.
- **Install, sync and handover scripts** ([infra/buzz/agents/](infra/buzz/agents/)). Their catalog
  is [docs/FUNCTIONS_CATALOG.md](docs/FUNCTIONS_CATALOG.md); operations are in
  [infra/buzz/README.md](infra/buzz/README.md).
- **Authentication**: the Claude agents use an Anthropic API key (`ANTHROPIC_API_KEY`) or a
  Claude Code token (`claude setup-token`, any plan that includes Claude Code), stored in
  `secrets/claude.env`; the Orchestrator logs Codex in with a ChatGPT account (device code).
  Check the providers' terms for unattended use before choosing a subscription token. All agents on one account share its usage limits, together
  with your own direct sessions, so concurrency is the critical resource.

## 7. Conversation language

The agents talk to the Owner, and to each other, in the language set per project:

```bash
# /srv/agents/<project>/project.env
TEAM_LANGUAGE="English"      # default when unset; e.g. "Romanian", "German"
```

`render_team.sh` writes the setting into the project's `team.md`, which every role reads, so a
change applies after re-rendering and restarting the agents. Code, commands, file names, commit
messages and code comments stay in English whatever the setting.

## 8. Known limitations

- Two gates are enforced by a script, not only by prompts (advice from the Buzz team): `import_lab.sh`
  refuses a handover unless the Owner's signed message approved the current plan before the work started
  and every reviewer the plan names signed a passing verdict on the exact commit. The rest of the protocol
  is enforced by prompts: there is no task graph and no mandatory budget.
- The Auditor/Developer separation is procedural: the roles of one project share the same Linux
  user.
- A long chain consumes the same token budget I need for direct work.
- Operating it requires someone who knows Linux, systemd and git; it is not plug and play.

## 9. Reading path

**30 minutes:** this file → [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) §1–3 →
[infra/buzz/roles/team-header.md](infra/buzz/roles/team-header.md) →
[infra/buzz/roles/audit.md](infra/buzz/roles/audit.md).

**2 hours:** also [docs/AI_WORKFLOW.md](docs/AI_WORKFLOW.md), the
[orch](infra/buzz/roles/orch.md), [dev](infra/buzz/roles/dev.md) and
[audit](infra/buzz/roles/audit.md) roles, the "slim" draft, [docs/PROJECTS.md](docs/PROJECTS.md)
and [infra/buzz/README.md](infra/buzz/README.md) for operations.

## 10. Layout

| Path | Content |
|---|---|
| `docs/` | architecture, workflow (risk levels, STOP), projects and onboarding, functions catalog, task-folder templates, protocol proposals (`docs/proposals/`) |
| `infra/buzz/roles/` | the role prompts (`<role>.md`), role settings (`<role>.role`), shared header and skills |
| `infra/buzz/agents/` | scripts and systemd templates that install, run, sync and hand over the agents |
| `infra/buzz/templates/` | the prompt for taking a delivered task into the real repository |
| `examples/` | the private repository's own agent-instruction files (`CLAUDE.md`, `AGENTS.md`, `/learn-project`), renamed so they are not loaded automatically; see [examples/README.md](examples/README.md) |
| `scripts/check_repository_safety.sh` | the check the private repository runs in CI to keep project data and secrets out |

## 11. About this edition

- It is generated from a private repository, **without git history**, then translated from
  Romanian. Some phrases may read slightly artificially because of the anonymization.
- Project names are replaced with `ProjA`…`ProjD` (and `proja`…`projd` in paths and user names);
  addresses with `example`.
- Some referenced documents are not included: the task register (`todo.md`), the server inventory
  (`docs/INFRA.md`), old task history, project-specific reports, some operational scripts
  (merge, publishing, relay migration, token setup) and retired code. A path that leads nowhere
  points to such a file.
- `OLD-NNN`, `PC-NN`, `PB-…` and `FORJA-NNN` are task or objective numbers, kept so the
  references match.
- It contains no keys, tokens or project data.

## 12. Feedback

Issues are welcome, especially on these questions: what in section 5 would change the way you
work, and what have you already solved differently? Where do you see unnecessary ceremony? How do
you check an AI assistant's work before merging? Do you have a cheaper way to get an independent
review?

Contributions: this repository is a published edition of a private one, so changes are ported by
hand. Pull requests are welcome for small fixes (typos, broken links, unclear wording); for
anything larger, please open an issue first.

## 13. Author

Liviu Stoica — [LinkedIn](https://www.linkedin.com/in/liviu-stoica/)

## 14. License

- Code (shell and Python scripts, systemd and Compose files, `*.role` settings):
  [MIT](LICENSE).
- Documentation and prompts (`*.md`): [CC BY 4.0](LICENSE-docs).

Copyright (c) 2026 Liviu Stoica.
