# Examples

These are the agent-instruction files of the private Forja repository, translated and anonymized.
They are renamed and kept out of `.claude/` and `.agents/`, so that opening this repository with
Claude Code or Codex does not load them as instructions for your own agent.

| File | What it is | Name in a real repository |
|---|---|---|
| `CLAUDE.example.md` | the Claude Code guide of the private repository: sources, style, firm rules, final report format | `CLAUDE.md` |
| `AGENTS.example.md` | the same, for Codex | `AGENTS.md` |
| `REPOSITORY_POLICY.md` | what may and may not be versioned, and which steps need separate human approval | `REPOSITORY_POLICY.md` |
| `claude-code/commands/learn-project.md` | the `/learn-project` command: classify a task, load only the context it needs | `.claude/commands/learn-project.md` |
| `codex/skills/learn-project/SKILL.md` | the same procedure as a Codex skill | `.agents/skills/learn-project/SKILL.md` |

To try them, copy them into your own repository under the name in the last column and adapt
paths, project names and rules. They describe the original setup, so they mention files that are
not in this edition (`todo.md`, `docs/INFRA.md`).
