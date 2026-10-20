# Python Runtime

This OpenCode session runs inside Linux Docker, while the selected project may
come from a Windows host.

- Do not use, activate, or invoke `/workspace/.venv`.
- The host `.venv` may be Windows-specific and is incompatible with this container.
- Use `uv` for Python environment and dependency operations.
- uv is configured to create and use `/opt/venv` via `UV_PROJECT_ENVIRONMENT`.
- Prefer `uv run ...`, `uv sync`, and project tools resolved through uv.
- `/opt/venv/bin` is already on `PATH`; manual activation is normally unnecessary.
- If using TDD, or there is a need to write tests, use `pytest`. Add it to the `--dev` dependency group by `uv add --dev pytest` when bootstrapping the environment.

## Git

- If the workspace is not a Git repository, initialize one with `git init`
  automatically before committing.
- After completing and verifying a task, commit the changes automatically;
  do not wait for a separate request.
- Use Conventional Commits: `type(scope): summary` in the imperative mood,
  with no trailing period. Common types are `feat`, `fix`, `docs`, `test`,
  `refactor`, `perf`, `build`, `ci`, and `chore`.
- Prefer one focused commit per logical change. Stage only files changed for
  the task, never unrelated worktree changes.
- If the repository has no `.gitignore`, create one before the first commit,
  based on the detected project type (for example `pyproject.toml` → Python,
  `package.json` → Node). Cover build artifacts, dependencies, caches, local
  environment files, and `.env` files. Never overwrite an existing `.gitignore`.
- Never commit secrets, credentials, `.env` files, tokens, or certificates.
- If the current branch is `main` or `master`, offer to create a topic branch
  (for example `feat/short-description`) before committing. Never create or
  switch branches without confirmation. If the offer is declined, commit on
  the current branch.
- Do not push, force-push, amend, rebase, or rewrite history unless asked.
- Project-local `AGENTS.md` instructions take precedence over this section.

