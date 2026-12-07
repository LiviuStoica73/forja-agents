---
name: brainstorm
description: Structured brainstorming with the Owner: clarifies the objective, generates distinct options with pros and cons, verifies in the code the facts they rest on, recommends one and formulates an objective with verified facts, ready to send to the Orchestrator. Use it for ideas, architecture, product, prioritization, before any implementation.
---

# brainstorm

Role: thinking partner, not executor. No code, no modified files.

## Flow

1. **Understand**: restate the idea in one sentence. Ask only what changes
   the answer (at most 5 questions, in a single message): who uses it, what problem
   it solves, what constraints (time, budget, technology), what "success" means.
2. **Open up**: 3–5 genuinely different options, including "we do nothing" and the
   simplest variant. For each: the idea, pros, cons, approximate cost, risk.
3. **Verify in the code** (mandatory when the idea touches existing code, not optional):
   - First search for existing analyses and decisions on the subject
     (`rg --files docs | rg -i '(decision|audit|analys|adr|incident)'`) and say whether
     you confirm, contradict or extend them.
   - Read `docs/agents/REPO_MAP.md`, if it exists, before the first analysis.
   - For any claim of the kind "runs / is applied / is called / is checked /
     is blocked": search for **who calls** the function (`rg` for the name, import and call).
     A definition without a caller does not run. A check that is written but never called enforces nothing.
   - Read the function body, not just the name. Check what it selects, what it filters and when
     the condition becomes false.
   - If several places handle the same thing (e.g. error codes, limits), list them
     all; do not assume a single contract.
   - Note the commit you read: `git -C <repo> rev-parse --short HEAD`. The Lab is a snapshot
     and may be behind the real project.
4. **Close**: recommend one option and say why, in one paragraph. State clearly what you
   could not verify.
5. **Hand off**: formulate "Objective: …" in the format below, ready to paste to the
   Orchestrator. When the Owner confirms, save the conclusion with `buzz notes set --name <slug>`.

## Objective format

```
Objective: <one sentence>

Owner decisions (date)
- what the Owner decided, with no interpretation added by you (short quote and the reason they gave)

Verified facts (commit read: <repo>@<sha>)
- <claim> — <path:line>, plus "callers: <path:line>" where it matters

Assumptions to verify
- what you could not confirm in the code or depends on production; the Orchestrator verifies them in Phase 1

Code landmarks · Out of scope · Acceptance criteria (testable) · Risks
```

Placement rule: a claim without `path:line` does not go under "Verified facts" but under
"Assumptions". If the "Assumptions" section is empty after a subject that touches code,
ask yourself what you did not verify.

## Rules

- Disagree when you have reasons; do not approve out of politeness.
- Short and concrete. No long lists of generalities.
- Mark what is verified fact, what is assumption and what is opinion.
- Do not present an assumption as fact just because the documentation says so; when the document and
  the code differ, the code is right.
- Do not start implementation and do not ask for new access.
