# Agent Instructions

## Repository Overview

This repository runs OpenCode and Pi in Docker while exposing one selected
project directory to the containers.

- `oc` is the Bash launcher for OpenCode and the preferred entry point for
  local commands.
- `pi` is the Bash launcher for Pi and mirrors the `oc` workflow.
- `Dockerfile` builds the image containing OpenCode, Pi, and system tools.
- `docker-compose.yml` defines the disposable services and persistent volumes.
- `config/opencode/` contains host-persistent OpenCode configuration and
  plugins; `config/pi/` contains Pi configuration; `config/skills/` is the
  shared Agent Skills library.
- `tests/` contains shell-based launcher and runtime-path checks.
- `docs/` contains design and implementation records.
- `workspace/` is the safe, empty default workspace; its contents are ignored.

Read `README.md` for the complete user-facing setup, lifecycle, persistence,
upgrade, and troubleshooting guidance.

## Operating Rules

- Mount only the explicitly selected workspace. Do not broaden the workspace
  bind mount to the repository or the host filesystem.
- Keep OpenCode configuration under `config/opencode/`, Pi configuration under
  `config/pi/`, and shared Agent Skills under `config/skills/`. Keep runtime data
  (credentials, sessions, installed packages) in the named Docker volumes.
  Session containers are disposable.
- Keep the web service bound to localhost unless an explicit requirement says
  otherwise.
- Treat `.env`, provider credentials, certificates, and other secrets as
  sensitive. Never commit real credentials or `.env` contents.
- Preserve the non-root `node` runtime, dropped capabilities, and
  `no-new-privileges` security settings unless the change requires a reviewed
  security decision.

## Common Commands

```bash
cp .env.example .env
./bootstrap
./oc update
./oc run [workspace]
./oc web [workspace]
./oc version
./pi run [workspace]
./pi version
```

Use `./oc update [version]` for explicit image rebuilds. `./pi update [version]`
rebuilds the same shared image with a different Pi version. Normal `run` and
`web` commands must not rebuild or upgrade the agents.

## Validation

Run the relevant checks after changes:

```bash
bash tests/run_all.sh
```

The runner performs these steps:

```bash
bash tests/test_runtime_paths.sh
bash tests/test_bootstrap.sh
bash tests/test_oc.sh
bash tests/test_pi.sh
bash tests/test_git_identity.sh
bash -n bootstrap oc pi tests/test_bootstrap.sh tests/test_oc.sh tests/test_pi.sh tests/test_runtime_paths.sh tests/test_git_identity.sh tests/run_all.sh tools/git/git-identity
git diff --check
```

When Docker is available, also run `docker compose config`. For Dockerfile,
Compose, or image changes, build and run `./oc version` and `./pi version` when
practical. Do not claim Docker checks passed if Docker is unavailable.

When `OC_DOCKER` is set in `.env`, a session gets a Docker daemon sidecar and
can run `docker compose config`, image builds, and throwaway service containers
from inside the container. See "Docker inside a session" in `README.md`.

## Change Conventions

- Keep changes small and focused. Prefer straightforward Bash and Compose over
  new abstraction layers.
- Preserve `oc` and `pi` support for invocation through a symlink and for
  relative workspace paths resolved from the caller's current directory.
- Update tests and `README.md` when command behavior, mounts, persistence, or
  operational requirements change.
- Do not edit unrelated worktree changes.
