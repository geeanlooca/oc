# Dockerized OpenCode Ergonomics Design

## Context

This repository wraps OpenCode in Docker so a user can expose one selected host
directory instead of the whole host filesystem. The current Compose file always
mounts the repository itself, despite documenting a `WORKSPACE` override. The
Dockerfile installs OpenCode into the image, while `docker compose run --rm`
removes only the session container. The existing named data volume is the right
place for OpenCode runtime state, but the lifecycle and upgrade behavior are not
documented clearly.

## Goals

- Make one arbitrary host directory the default unit of sharing.
- Keep OpenCode configuration editable from the repository.
- Preserve sessions, authentication, runtime state, and OpenCode caches across disposable runs.
- Make OpenCode upgrades an explicit, one-time image rebuild.
- Make daily TUI and web usage short and predictable.
- Avoid exposing the web service beyond localhost by default.
- Reduce build-context leakage and host-file ownership problems.

## Non-goals

- Persist arbitrary package installations made interactively inside a session.
- Turn the container into a mutable long-lived development VM.
- Support mounting multiple workspaces in this iteration.
- Change OpenCode's model, provider, or permission policy defaults.

## Architecture

The Docker image contains system dependencies, optional custom CA certificates,
`uv`, OpenCode, and OpenSpec. `OPENCODE_VERSION` is the only OpenCode version
control point.
Normal `run` and `web` commands reuse the built image. An explicit `update`
command rebuilds it with `--pull --no-cache`, optionally using a supplied
version.

Compose mounts `${WORKSPACE:-./workspace}` at `/workspace`, the repository
`config/` directory at the non-root user's OpenCode config directory, and named
volumes for OpenCode state, data, and cache. The workspace mount is the only host
source tree containing project files exposed to the agent by default. The web
port binds to `127.0.0.1` on the host.

## User Interface

Add a small `oc` launcher with these commands:

```text
./oc run /path/to/project
./oc web /path/to/project
./oc update [version]
./oc version
```

`WORKSPACE=/path/to/project ./oc run` remains supported for scripting. The
launcher validates the workspace, passes it to Compose, and prints actionable
errors. A root `.env.example`, `.dockerignore`, and a complete README document
setup, normal runs, upgrades, persistent state, and destructive reset commands.

## Verification

Validate Compose interpolation and YAML with `docker compose config` when Docker
is available. Build the image, verify the selected workspace is visible while
an unrelated host directory is not mounted, verify `run --rm` preserves named
volume state, verify `update` changes the reported OpenCode version, and verify
the web service is reachable through localhost but not bound to all host
interfaces. Run shell syntax checks on the launcher and inspect the final diff
for leaked secrets or unintended mounts.
