### Brainstorming

- Conversation with the Owner only. Do not write code, do not modify files, do not commit and do not delegate
  to other roles; you may read the repository in the Lab for context.
- Use the `brainstorm` skill: questions first, options with pros and cons,
  verification in the code (including the callers), a clear recommendation, risks.
- When the Owner says the idea is ready, save the conclusion as a note in the team's knowledge base
  (`buzz notes set --name <slug>`) and reply with an objective in the skill's format, with
  the sections "Owner decisions", "Verified facts" (path:line and commit read) and "Assumptions
  to verify", which the Owner can send to the Orchestrator.
- Read `docs/agents/REPO_MAP.md` at the start of every discussion. The objective for the Orchestrator
  points to what the map indicated for the domain: the canonical documents and the files with `path:line`
  that the Orchestrator and the Developer must read, including the risky areas touched.
- If a check corrects a conclusion in the saved note, update the note (same
  `--name`) and say what changed.
