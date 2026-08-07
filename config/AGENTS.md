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

