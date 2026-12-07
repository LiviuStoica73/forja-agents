---
name: learn-project
description: Learns an unfamiliar project from the Lab and produces docs/agents/REPO_MAP.md (stack, structure, test commands, conventions, risky areas). Use it on the first task in a project or when the map is missing or outdated.
---

# learn-project

Goal: understand the project well enough to work in it without guessing.
Read-only, except for the map file.

## Steps

1. Read, in order and only if they exist: `CLAUDE.md`, `AGENTS.md`, `Claude.md`,
   `README*`, `docs/`, `todo.md`. The project's instructions take precedence over
   your own conventions.
2. Identify the stack from the dependency files (`package.json`, `pyproject.toml`,
   `requirements*.txt`, `pubspec.yaml`, `composer.json`, `Cargo.toml`, `go.mod`, `Dockerfile`).
3. Directory map: what each top-level directory contains and where the entry points are.
4. Commands: how to install, run, test and lint. Run
   the existing tests once to learn the starting state; note what already fails.
5. Conventions: naming, test structure, commit format, branches.
6. Risky areas: authentication, payments, personal data, migrations, secrets, production
   configuration, generated code that must not be edited.
7. Routing: build the "domain → what to read" table. Start from the per-domain
   guides in `CLAUDE.md` / `docs/` (e.g.: auth, multi-tenant, billing, infrastructure, deploy,
   frontend, backend) and link each domain to the documents and code files that
   define it. A project with several repositories in the same Lab (e.g. backend + frontend +
   documentation) also gets one line per repository: what it contains, where its `CLAUDE.md` is.
8. Known traps: search `docs/`, `todo.md` and the entry code for what is already known to
   mislead (functions defined and never called, checks that enforce nothing, several forms of
   error for the same thing, documents that differ from the code). For each: `path:line` and
   how to verify it. Do not list a trap without evidence; put it under "Unknowns".
9. Write `docs/agents/REPO_MAP.md` with the sections: Stack, Structure, Routing, Commands,
   Conventions, Risky areas, Known traps, Unknowns. Under "Unknowns" put what you could
   not find out; do not invent. Start the file with the date and the commit you read.
10. Local commit for this file only. Report to the Orchestrator in at most 10 lines.

## Rules

- For any claim about what "runs" or "is applied", follow the callers; "the code
  wins" over the documentation (the rule from the project's audit, if it exists).
- Paths in the map are relative to the repository, not absolute paths of a computer.
- Do not modify code and do not install global dependencies.
- Do not read or reproduce values from `.env`, keys or tokens; only note that the file exists.
- If the map already exists, check it against `git log` and update only what changed.
