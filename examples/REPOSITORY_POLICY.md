# Forja — repository policy

- The GitHub repository `<owner>/Forja` is `private`; changing its visibility requires
  separate human approval and a secrets check.
- Not versioned: data of served projects, Nostr keys (`*.nsec`, `*.keypair`),
  `secrets/`, `.env`, Claude/Codex/GitHub tokens. They live in `~/buzz-home/` (700) and
  `/srv/agents/<project>/secrets/` (640). `scripts/check_repository_safety.sh` checks this in CI.
- Commit, push, merge, installation on the RTX (`sudo`) and restarting agents are distinct approvals.
- `.githooks/pre-push` blocks direct push to `main` (enable with: `git config core.hooksPath .githooks`).
  The `FORJA_ALLOW_MAIN_PUSH=1` override is reserved for an explicit approval.
- Controlled merge: `FORJA_MERGE_APPROVED=1 scripts/merge_pr.sh <PR>`, only after human approval.
- Agents run as dedicated Linux users per project (`proja-runner`, `projb-runner`,
  `projc-runner`, `projd-runner`), without the owner's token, without the `docker` group and without access to `/home`.
