# Forja — capability register

Labels: `PLANNED`, `IN_PROGRESS`, `IMPLEMENTED` (in code, with evidence), `PILOT_VALIDATED` (run on a
real project), `DEPRECATED`, `REJECTED`. The evidence is in the referenced task directories.

| Capability | Status | Evidence / notes |
|---|---|---|
| Closed Buzz relay, images pinned by digest | `IMPLEMENTED` | OLD-020 E1, `infra/buzz/compose.relay.yml` |
| Tailnet access (Mac, Android, QR pairing) | `IMPLEMENTED` | OLD-021 (in `todo.md` of ProjA-Platform) |
| Per-project, isolated agents (runner, systemd, network) | `IMPLEMENTED` | OLD-022; isolation verified on ProjB 2026-10-07 |
| Library of 6 roles, replicated in 4 projects | `IMPLEMENTED` | OLD-023, `infra/buzz/roles/` |
| "ro" Labs locked via `chmod` | `IMPLEMENTED` | OLD-023 handoff §3 |
| Automatic sync mirror ↔ Lab ↔ `buzz/<role>` | `IMPLEMENTED` | `autosync.sh`, `sync_labs.sh`; active on projc, projd |
| Handover of the delivery into the project (`import_lab.sh` + prompt) | `PILOT_VALIDATED` | ProjC `insert-media`, 2026-10-15 |
| Claude's own identity in Buzz (`buzz-claude`) | `IMPLEMENTED` | commit `e21c172` |
| Full chain Orchestrator → Dev → Audit → Security | `PILOT_VALIDATED`, inefficient | ProjC PC-20 (1h36m), insert-media (7 h, not mergeable) |
| "Slim" protocol | `IN_PROGRESS` | `docs/proposals/SLIM_PROTOCOL.md`; modes, severity threshold and fix-cycle limit already in the roles; rest awaits decision FORJA-003 |
| Agent activity view (`buzz_activity.sh`) | `IMPLEMENTED` | — |
| Token consumption measurement (`measure_tokens.py`) | `IMPLEMENTED` | PC-20 report |
| Relay + `/srv/agents` backup | `PLANNED` | FORJA-004 |
| RTX restart test | `PLANNED` | FORJA-005 |
| GPU Lease Manager | `IMPLEMENTED`, installation broken | FORJA-006 |
