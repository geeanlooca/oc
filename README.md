# Dockerized OpenCode

This repository runs [OpenCode](https://opencode.ai/) in a container while
sharing one selected project directory with it. The container does not receive
access to the host filesystem outside the selected workspace and this wrapper's
configuration.

## Requirements

- Docker Engine or Docker Desktop with Docker Compose v2
- A provider API key, either in `.env` or supplied through the environment
- A project directory to share with OpenCode

## Setup

Create the local environment file and build the image once:

```bash
cp .env.example .env
./oc update
```

Add provider credentials to `.env`. The file is ignored by Git and must never be
committed.

## Daily Use

Start the terminal UI for one project:

```bash
./oc run /absolute/path/to/project
```

The default workspace is the current directory:

```bash
./oc run
```

Explicit relative workspace paths are resolved from the current directory. The
environment form is useful for scripts or selecting a different project:

```bash
WORKSPACE=../project ./oc run
```

Run a one-shot prompt:

```bash
./oc run /absolute/path/to/project opencode run "add tests for the parser"
```

Start the web UI at <http://127.0.0.1:4096>:

```bash
./oc web /absolute/path/to/project
```

The web port is bound to localhost only. Change it with
`OPENCODE_WEB_PORT=4097` in `.env`.

Check the installed version:

```bash
./oc version
```

## Upgrading OpenCode

OpenCode is installed into the Docker image, not into the disposable session
container. Normal `run` and `web` commands reuse the existing image and do not
upgrade or rebuild OpenCode.

Upgrade explicitly when you want to change versions:

```bash
./oc update
```

This performs a fresh image rebuild with `--pull --no-cache` and installs the
version selected by `OPENCODE_VERSION`. To pin an exact release, set it in
`.env`:

```dotenv
OPENCODE_VERSION=1.2.3
```

Then run `./oc update`. A one-off exact version can also be supplied directly:

```bash
./oc update 1.2.3
```

Do not run an OpenCode self-updater inside a normal session and expect it to
survive. `docker compose run --rm` removes that container after the session;
the next session starts from the image again. Rebuilding the image is the
persistent upgrade operation.

## What Persists

| Location | Persistence | Purpose |
| --- | --- | --- |
| Selected workspace | Host bind mount | Project files and agent changes |
| `config/` | Host bind mount | Global OpenCode configuration and TUI settings |
| `opencode_data` | Docker named volume | Sessions, conversation history, and auth state |
| `opencode_state` | Docker named volume | OpenCode and Bun runtime state |
| `opencode_cache` | Docker named volume | Plugin downloads and OpenCode cache data |
| `oc-box:local` | Docker image | OpenCode and system tools |
| Session container | Disposable | Temporary process filesystem; removed by `--rm` |

Stopping a session does not remove the image or named volumes. The normal
Compose project name prefixes the volume names, such as
`<project>_opencode_data`, `<project>_opencode_state`, and
`<project>_opencode_cache`.

To remove the persistent OpenCode state and authenticate again:

```bash
docker compose down -v
```

This is destructive. It removes both named volumes, but it does not remove the
host workspace or `config/` files.

## Container Boundary

Only the selected workspace is mounted at `/workspace`. The repository itself
is not mounted there unless you explicitly choose it as `WORKSPACE`. The global
configuration is mounted separately at `/home/node/.config/opencode`.

The application runs as the non-root `node` user, drops Linux capabilities, and
uses `no-new-privileges`. On Linux, the selected host directory must be writable
by UID 1000, the default UID of the image's `node` user. Docker Desktop usually
handles this mapping automatically; on native Linux, adjust the directory
ownership or permissions if writes are denied.

The company CA is installed while building the image. After changing
`exampleCA.crt`, run `./oc update` so the system certificate bundle is rebuilt.

## Terminal Tools

The image includes tmux, Vim, ripgrep, and fzf. The checked-in tmux and Vim
configurations are installed together with TPM, Vundle, and their declared
plugins during the image build. After changing files under `tools/` or changing
plugin declarations, run `./oc update` to rebuild the image.

Interactive `./oc run` sessions start OpenCode in a tmux session named
`opencode`. Detaching uses normal tmux key bindings, but the session remains
inside the disposable Compose container and is removed when the command exits;
there is intentionally no persistent attach workflow.

## Verification

Run the launcher tests and shell checks without a Docker daemon:

```bash
bash tests/test_runtime_paths.sh
bash tests/test_oc.sh
bash -n oc tests/test_oc.sh
```

With Docker available, validate the rendered Compose file and image:

```bash
docker compose config
./oc update
./oc version
```

## Troubleshooting

### Fancy characters render as underscores inside tmux

If the OpenCode logo or other non-ASCII characters show as `_` under
`./oc run`, the tmux client is running without a UTF-8 locale. The image sets
`ENV LANG=C.UTF-8` for this; if you still see underscores, rebuild the image
with `./oc update` so your image picks up that setting. As a one-off
workaround, run:

```bash
docker compose run --rm -e LANG=C.UTF-8 opencode tmux new-session -A -s opencode opencode
```
