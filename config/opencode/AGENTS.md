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

## Code Structure

- Prefer fewer, cohesive modules. Do not create a module for a single function
  or a handful of small helpers; split only along genuinely independent domains.
- Prefer one CLI entry point with subcommands over one module per command.
  Never duplicate argparse boilerplate (dates, filters, store paths) between
  commands; factor shared arguments into a common parser.
- Do not add compatibility shims, wrapper scripts, or "kept for backwards
  compatibility" placeholders in pre-1.0 projects.
- Library code raises domain exceptions (`ValueError`, `RuntimeError`); only
  `main()`/`argparse` turns errors into `SystemExit`. Never raise `SystemExit`
  inside parsing or processing functions, or inside generators.
- Shared constants (file suffixes, date formats, path layouts) and helper
  functions have exactly one definition. Copy-paste between modules is a bug.
- Use dataclasses for record-shaped data instead of dicts with string keys.
- Never import underscore-private names from another module; promote the name
  or move the shared code.

## Git

- Initialize Git automatically only when the workspace clearly looks like a
  project: it has project markers such as `pyproject.toml`, `setup.py`,
  `package.json`, `go.mod`, `Cargo.toml`, `Makefile`, or `CMakeLists.txt`, or
  contains its own source files. Never run `git init` in the filesystem root, a
  home directory, a system directory (`/home`, `/root`, `/usr`, `/etc`, `/opt`,
  `/var`), or a directory that only contains other repositories. If it is
  unclear whether the directory is a project, ask before initializing.
- If the workspace is not a repository and does not qualify for automatic
  initialization, do not initialize or commit; report that instead.
- After completing and verifying a task, commit the changes automatically;
  do not wait for a separate request.
- Use Conventional Commits: `type(scope): summary` in the imperative mood,
  with no trailing period. Common types are `feat`, `fix`, `docs`, `test`,
  `refactor`, `perf`, `build`, `ci`, and `chore`.
- Make cohesive commits: one commit per logical change, grouping every file
  that change needs. Do not split work into per-file or per-line commits; each
  commit should tell one clear story, pass tests on its own, and not mix
  unrelated worktree changes.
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

## Writing (ASD-STE100)

- Use approved words with one meaning and one part of speech; use one term per
  item. Domain nouns and verbs are allowed as technical terms.
- Use American English spelling, active voice, and simple tenses only:
  infinitive, imperative, present, past, future, past participle as adjective.
  No perfect tenses, auxiliaries, or `-ing` verbs.
- Use a verb for an action, not a noun. No phrasal verbs.
- Procedures: imperative, one instruction per sentence, maximum 20 words.
- Descriptions: maximum 25 words per sentence, one topic and maximum 6
  sentences per paragraph.
- Put the condition first: "If X, do Y." Keep articles, `that`, and full words.
  No contractions.
- Maximum 3 nouns in a multi-word noun. No semicolons and no Latin
  abbreviations (`e.g.`, `i.e.`, `etc.`).
- Use `can`, `will`, and `must`; avoid `should`, `would`, `may`, `might`, and
  `could`.
- Safety: start with `WARNING` or `CAUTION` and a command or condition, then
  give the risk.
- Use vertical lists for complex text. Keep terminology consistent.

