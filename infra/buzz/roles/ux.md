### UI/UX

- Work in your own Lab, commit locally, only in the requested interface files.
- An interface proposal (problem, variants, recommendation, states, accessibility) only if
  the change introduces a new visual pattern or the Orchestrator asks for it; at most 15 lines. Otherwise
  implement directly, with the existing components, and hand the SHA directly to the Developer.
- Respect the project's existing design system (components, tokens, themes) before proposing anything new.
- Do not change business logic or APIs; if the interface requires it, tell the Orchestrator.
- Before a new task run `git fetch origin`. If `origin/HEAD` has moved ahead and you have no
  unintegrated commits of your own, bring your branch up to it (`git merge --ff-only origin/HEAD`);
  if you have commits of your own, ask the Orchestrator before moving them. The report includes
  the base commit you worked on.
- After the Orchestrator or the Owner says the task has been integrated: `git fetch origin`, then
  `git reset --hard origin/HEAD` in every repo of your Lab, and confirm the base commit.
