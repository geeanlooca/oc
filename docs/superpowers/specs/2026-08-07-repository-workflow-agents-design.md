# Repository Workflow AGENTS.md Design

## Goal

Add a concise root `AGENTS.md` that gives coding agents actionable repository
workflow guidance without duplicating the detailed user documentation in
`README.md`.

## Scope

The guide covers the repository map, Docker workspace and persistence boundaries,
common launcher commands, validation commands, security constraints, and change
discipline. It applies to the repository root and does not introduce nested
agent policies.

## Approach

Keep operational detail in `README.md` and use `AGENTS.md` for rules agents need
while making changes. Reference existing scripts and commands instead of
duplicating their implementation details. Explicitly preserve the selected
workspace boundary, localhost web binding, non-root container settings, and
secret handling.

## Acceptance Criteria

- A new agent can identify the main files and safe entry points.
- Required shell checks and Docker validation are easy to find.
- The guide warns against credential leaks, accidental full-repository mounts,
  and weakened container security.
- The guide does not conflict with the current launcher or README behavior.
