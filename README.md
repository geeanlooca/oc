# Dockerized Coding Agents

This repository runs [OpenCode](https://opencode.ai/) and [Pi](https://pi.dev/)
in containers while sharing one selected project directory with them. The image
installs OpenCode V2, published as the `@opencode/cli` package, and Pi,
published as `@earendil-works/pi-coding-agent`. The containers do not receive
access to the host filesystem outside the selected workspace and this wrapper's
configuration.

## Requirements

- Docker Engine or Docker Desktop with Docker Compose v2
- BuildKit enabled (the default in current Docker versions)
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

### Install the launchers

Link `oc` and `pi` into `~/.local/bin` and add that directory to `PATH`:

```bash
./bootstrap
```

The script is idempotent. If a launcher path already exists, the script asks
before it replaces the file or link. Pass `--force` to replace existing files
or links without a prompt. The script never removes a directory. It selects
`~/.zshrc`, `~/.bashrc`, or `~/.profile` from `$SHELL`, then prints the file to
reload. After the reload, run `oc` or `pi` from any directory.

If `tmux` is installed, the script also adds the host-side clipboard and
extended-key settings to the active tmux configuration. It uses
`~/.config/tmux/tmux.conf` when that file exists, otherwise `~/.tmux.conf`.
Reload a running tmux server with `tmux source-file <file>`. Clipboard
forwarding still requires tmux 3.5a or newer.

### Multiple containers

Each session container starts its own private OpenCode server. The checked-in
`config/opencode/service.json` disables OpenCode V2's shared background service because
every container mounts the same runtime-state volume. Sharing the service
registration makes concurrent containers restart one another. Do not re-enable
the shared service while multiple containers may run.

### Git identity

Automatic commits need an author identity. Set it in `.env`:

```dotenv
GIT_USER_NAME=Your Name
GIT_USER_EMAIL=you@example.com
```

The container entrypoint writes both values to `/home/node/.gitconfig` at
startup, so they apply to every mounted project. A project-local
`git config user.name` or `git config user.email` still takes precedence for
that repository.

Verify the effective identity inside a container:

```bash
docker compose run --rm opencode git config --global --get user.name
docker compose run --rm opencode git config --global --get user.email
```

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

Resume the last session in the current workspace:

```bash
./oc run -c
```

Run a one-shot prompt:

```bash
./oc run /absolute/path/to/project opencode run "add tests for the parser"
```

Run without the container's tmux session (useful when you are already inside a
tmux session and want to avoid nesting):

```bash
./oc run --no-tmux /absolute/path/to/project
```

Start the web server at <http://127.0.0.1:4096>:

```bash
./oc web /absolute/path/to/project
```

OpenCode V2 dropped the `web` subcommand; this runs `opencode serve`, which runs
the same server in the foreground. The port is bound to localhost only; change it
with `OPENCODE_WEB_PORT=4097` in `.env`. The server is password protected: set
`OPENCODE_SERVER_PASSWORD` in `.env` for a stable password, or leave it unset and
use the generated password the server prints on startup.

Check the installed versions:

```bash
./oc version
```

The command prints the OpenCode, Pi, and uv versions. It needs no workspace
and works from any directory.

### Selective views

Sometimes a project should only reach a few files, for example one module or a
handful of files in a big repository. A **view** is a named selection of the
current directory's files. OpenCode then starts in a scratch folder where only
the selected files appear; every file is a **hard link** into the real
repository, so edits through a view land in the repo immediately, without a
sync step.

The selection lives in `<project>/.ocviews/<name>/` (`manifest.txt` plus,
next to it, the `scratch/` folder the agents work in). The whole folder is
registered in `.git/info/exclude`, so it never enters `git status`. Hard links
require the view folder to stay on the same filesystem as the project, which
is why it lives inside the project.

```bash
./oc view                     # interactive: run or create a view
./oc view new [--name NAME]   # pick files with fzf, create the view, start
./oc view my-view             # reopen an existing view
```

The picker runs inside the container: `fd`/`git ls-files` list candidate
files, and `fzf` marks entries with Tab. Picking a directory selects its
whole (git-ignored-aware) content. Esc or Ctrl-C cancels before anything is
created. Sessions, tmux handling, and `--no-tmux` flags work like `./oc run`.

Extend or shrink a selection later:

```bash
./oc view add my-view [files...]    # no arguments: pick more files
./oc view rm my-view [files...]     # no arguments: pick what to deselect
./oc view ls [name]                 # views, or the files of one view
```

Files an agent created inside a view can join the existing repo selection:

```bash
./oc view add my-view --from-scratch
```

Deleting a view unlinks the copies; the repo files keep their own links, so
this never loses edits:

```bash
./oc view del my-view
```

`./oc view check [name]` verifies that each view file still shares its inode
with the repo copy. A tool that saves by writing a temp file and renaming it
over the target breaks a hard link silently; `check` lists such files and
`./oc view check --repair NAME` copies the view content back into the repo and
relinks. `check --repair` also restores repo files that were deleted outside
the view while the view still holds their copy. The check runs as a report at
every session start.

### TUI navigation

OpenCode TUI settings live in `config/opencode/cli.json`. The transcript uses
an Alt-prefixed vim layer because the prompt keeps keyboard focus.

| Action | Keys |
| --- | --- |
| Scroll one line | `Alt+J` / `Alt+K` |
| Scroll half a page | `Alt+D` / `Alt+U` |
| Scroll one page | `Alt+F` / `Alt+B`, `PageDown` / `PageUp` |
| First / last message | `Alt+G` / `Alt+Shift+G`, `Home` / `End` |
| Next / previous user message | `Alt+N` / `Alt+P` |
| Open last session in this workspace | `Alt+O` |
| List sessions in this workspace | `Alt+L`, `Ctrl+X` then `L` |
| Open recent sessions and projects | `Ctrl+O` |
| Move menu selection | `Alt+J` / `Alt+K` |

The Alt bindings replace the `Alt+F`, `Alt+B`, and `Alt+D` prompt word
shortcuts. Use `Alt+Right`, `Alt+Left`, and `Alt+Delete` instead. The same
`Alt+J` and `Alt+K` keys move the selection in the session list, settings, and
other list dialogs.

The session list shows the current workspace because `tabs.scope` is `cwd`.
Press `Ctrl+A` in the list to toggle all projects. The last-session shortcut
comes from `config/opencode/plugins/last-session/` and opens the newest root
session for the workspace.

### OpenCode Quota plugin

The `@slkiser/opencode-quota` plugin shows provider quota, token use, and cost
in the TUI. It asks nothing of the model, so the context window stays clean.
OpenCode installs the plugin from the global config on the next start. No image
rebuild is needed.

| Command | Shows |
| --- | --- |
| `/quota` | Limits with use bars and reset times |
| `/quota_usage [range]` | Tokens and API cost; `today` (default), `24h`, `7d`, `30d`, `90d`, `all`, `session`, or `between` two dates |
| `/quota_status` | Setup check: logins, providers, pricing, and notices |
| `/quota_settings` | Provider switches and display settings (TUI only) |

Notes:

- The plugin needs OpenCode `2.0.26+`. Check the installed version with
  `./oc version`.
- Each provider shows rows after a login with `/connect`. Enable or disable
  providers in `/quota_settings`. A provider without a login shows no rows.
- OpenCode downloads the plugin into the `opencode_cache_v2` volume, so the
  copy survives container recreation. Update it with `opencode plugin update`
  in a session, then restart the session.
- Settings land in `config/opencode/opencode-quota/settings.jsonc` after you
  save them in `/quota_settings`; the bind mount keeps that file on the host.
- `./oc web` loads the same declaration. In web, the commands post a report in
  the chat; the plugin GUI exists only in the TUI and Desktop.

## Pi

Pi is installed alongside OpenCode and follows the same workspace and container
rules. It has no web UI; use its terminal UI, print/JSON, RPC, or SDK modes.

Start Pi for one project:

```bash
./pi run /absolute/path/to/project
```

The default workspace is the current directory, relative paths resolve from the
current directory, and `WORKSPACE` works the same as for OpenCode:

```bash
./pi run
WORKSPACE=../project ./pi run
```

Pass Pi arguments after the optional workspace. For example, run a one-shot
prompt in print mode:

```bash
./pi run /absolute/path/to/project --print "add tests for the parser"
```

Interactive `./pi run` sessions use a tmux session named `pi`. Use `--no-tmux`
to run Pi directly, or `--tmux` to force the session; the flags behave the same
as for `./oc run`.

Authenticate with `/login` inside Pi, or supply provider API keys in `.env`.
Pi's auth, sessions, and installed packages persist in the `pi_data` volume.

Pi's agent directory (`~/.pi/agent`) is configured from the host, mirroring
the OpenCode setup:

| Host path | Container path | Purpose |
| --- | --- | --- |
| `config/pi/settings.json` | `/home/node/.pi/agent/settings.json` | User settings (model defaults, thinking level, theme, retry, compaction, package declarations) |
| `config/pi/extensions/` | `/home/node/.pi/agent/extensions/` | TypeScript extensions (tools, commands, event handlers) |
| `config/pi/prompts/` | `/home/node/.pi/agent/prompts/` | Prompt templates exposed as `/` commands |
| `config/pi/themes/` | `/home/node/.pi/agent/themes/` | Custom theme files |
| `config/skills/` | `/home/node/.pi/agent/skills/` | Agent Skills library, shared with OpenCode |

Edit these files on the host and run `/reload` inside Pi to apply them.
Credentials (`auth.json`) and session history stay in the `pi_data` volume and
never touch the repository. Keep the mounted files and directories in place:
Docker creates empty directories for missing bind-mount sources, which would
shadow Pi's real config. See the [Pi configuration docs](https://pi.dev/docs/configuration)
for every supported file, including `keybindings.json`, `mcp.json`, and
`APPEND_SYSTEM.md`, which can be mounted the same way when needed.

Check the installed versions:

```bash
./pi version
```

The output is the same as `./oc version` and lists OpenCode, Pi, and uv.

## Upgrading OpenCode, Pi, and uv

OpenCode, Pi, and uv are installed into the Docker image, not into the
disposable session container. Normal `run` and `web` commands reuse the existing
image and do not upgrade or rebuild those tools.

Refresh the agent tools with a fast update:

```bash
./oc update
```

This rebuilds the agent layer and installs the versions selected by
`OPENCODE_VERSION` and `PI_VERSION`. It reuses the cached base image, system
packages, uv, fzf, lazygit, and terminal plugins. It does not pull the base image. A
`latest` value resolves to the newest release. A pinned value stays unchanged.

To refresh the base image and reinstall every layer, run:

```bash
./oc update --full
```

This uses `--pull --no-cache`. Run it periodically for Debian security updates
and when you want a clean rebuild.

`OPENCODE_VERSION` pins the `@opencode/cli` (OpenCode V2) release. `PI_VERSION`
pins `@earendil-works/pi-coding-agent`. To pin exact releases, set them in
`.env`:

```dotenv
OPENCODE_VERSION=2.0.31
PI_VERSION=0.85.0
UV_VERSION=0.8.15
```

Then run `./oc update` or `./pi update`. Both commands rebuild the shared
image. Both modes accept a one-off exact version:

```bash
./oc update 2.0.31
./oc update --full 2.0.31
```

A one-off exact Pi version is supplied through the Pi launcher:

```bash
./pi update 0.85.0
./pi update --full 0.85.0
```

Because OpenCode and Pi share the image, either update command refreshes both
agents from their configured versions.

A fast update does not refresh uv while `UV_VERSION=latest`. Run
`./oc update --full` to reinstall uv at the newest release. Changing
`UV_VERSION` invalidates the system layer on either path.

For a one-off uv version, override it in the environment:

```bash
UV_VERSION=0.8.15 ./oc update
```

A running session keeps the image it started with. Restart the session to use
the new image.

Do not run an OpenCode or Pi self-updater, or `pipx upgrade uv`, inside a normal
session and expect it to survive. `docker compose run --rm` removes that
container after the session; the next session starts from the image again.
Rebuilding the image is the persistent upgrade operation.

## What Persists

| Location | Persistence | Purpose |
| --- | --- | --- |
| Selected workspace | Host bind mount | Project files and agent changes |
| `config/opencode/` | Host bind mount | Global OpenCode configuration, TUI settings, service mode, and plugins |
| `config/pi/` | Host bind mount | Pi settings, extensions, prompt templates, and themes |
| `config/skills/` | Host bind mount | Shared Agent Skills for OpenCode and Pi |
| `opencode_data_v2` | Docker named volume | Sessions, conversation history, and auth state |
| `opencode_state_v2` | Docker named volume | OpenCode and Bun runtime state |
| `opencode_cache_v2` | Docker named volume | Plugin downloads and OpenCode cache data |
| `pi_data` | Docker named volume | Pi auth, sessions, and installed packages |
| `uv_cache` | Docker named volume | Python package cache for `uv`, shared by both agents |
| `dind_certs` | Docker named volume | TLS material for the optional Docker sidecar |
| `dind_rootless_data` | Docker named volume | Rootless Docker sidecar image store |
| `dind_privileged_data` | Docker named volume | Privileged Docker sidecar image store |
| `oc-box:local` | Docker image | OpenCode, Pi, and system tools |
| Session container | Disposable | Temporary process filesystem; removed by `--rm` |

The `_v2` volumes are used because OpenCode V2 has its own storage format. The
legacy `opencode_data`, `opencode_state`, and `opencode_cache` volumes are left
untouched so V1 data remains available for rollback.

Stopping a session does not remove the image or named volumes. The normal
Compose project name prefixes the volume names, such as
`<project>_opencode_data_v2`, `<project>_opencode_state_v2`,
`<project>_opencode_cache_v2`, `<project>_pi_data`, and `<project>_uv_cache`.

To remove the persistent OpenCode and Pi state and authenticate again:

```bash
docker compose down -v
```

This is destructive. It removes all named volumes, including the legacy V1
volumes, `uv_cache`, and the Docker sidecar volumes, but it does not remove the
host workspace or the files under `config/opencode/` and `config/pi/`.

## Container Boundary

Only the selected workspace is mounted at `/workspace`. The repository itself
is not mounted there unless you explicitly choose it as `WORKSPACE`. OpenCode's
configuration is mounted from `config/opencode/` at
`/home/node/.config/opencode`. Pi's declarative configuration is mounted from
`config/pi/` into `/home/node/.pi/agent/`; its credentials, sessions, and
installed packages stay in the `pi_data` volume. The shared Agent Skills
library is mounted from `config/skills/` into both agents.

The application runs as the non-root `node` user, drops Linux capabilities, and
uses `no-new-privileges`. On Linux, the selected host directory must be writable
by UID 1000, the default UID of the image's `node` user. Docker Desktop usually
handles this mapping automatically; on native Linux, adjust the directory
ownership or permissions if writes are denied.

### Custom CA certificates

The image can trust a private certificate authority. Put one or more `.crt`
files in `certs/` and run `./oc update` so the build installs them. The
directory is ignored by Git except for `certs/.gitkeep`, so local certificates
stay out of the repository. An empty `certs/` directory is valid.

## Docker inside a session

Sessions normally have no Docker daemon. Set `OC_DOCKER` in `.env` to let
agents run `docker` commands and start throwaway services such as a database
for integration tests. Pass `--dind` for one session, or `--dind=privileged`
for the privileged tier. The flag wins over the environment value, and the
environment value wins over `.env`.

```bash
OC_DOCKER=1 ./oc run /path/to/project
./oc run --dind /path/to/project
./oc web --dind /path/to/project
./pi run --dind /path/to/project
./oc view my-view --dind
```

The flag must come before the optional workspace path; view sessions accept
it after the view name.

| `OC_DOCKER` | Sidecar service | Tier |
| --- | --- | --- |
| `0` (default) | none | No Docker daemon |
| `1` or `rootless` | `dind` | Unprivileged rootless daemon |
| `privileged` | `dind-privileged` | Privileged daemon |

With `OC_DOCKER` set, `./oc run`, `./oc web`, and `./pi run` start the selected
sidecar, wait for its healthcheck, and pass `DOCKER_HOST`,
`DOCKER_TLS_VERIFY`, and `DOCKER_CERT_PATH` to the session. The daemon listens
with TLS on the Compose network only. The Docker CLI, `docker compose`,
Buildx, and testcontainers work without more setup.

To publish a port of an inner container, use `-p` as usual. The port binds to
the sidecar's interface, so the session reaches it at `tcp://dind:<port>` or
`tcp://dind-privileged:<port>`. Image layers persist in the per-tier named
volumes, so a pulled image such as `postgres:17` stays warm across sessions.

Stop the sidecar or clean its images with Compose:

```bash
docker compose --profile docker down
docker compose --profile docker exec dind docker system prune -af
```

Use `--profile docker-privileged` for the privileged tier. `docker compose down
-v` also removes the sidecar image stores and TLS material.

### Rootless tier

The rootless daemon runs as the unprivileged `rootless` user inside a user
namespace. The agent gains no host-root capability. The sidecar needs these
host settings:

- Unprivileged user namespaces enabled. The daemon refuses to start when
  `/proc/sys/kernel/unprivileged_userns_clone` is `0` or
  `/proc/sys/user/max_user_namespaces` is `0`.
- `/dev/net/tun` for slirp4netns networking and `/dev/fuse` for fuse-overlayfs
  storage, visible to the host Docker daemon.
- `seccomp`, AppArmor, and system paths unconfined for the sidecar container
  only (`security_opt` in `docker-compose.yml`), because nested containers
  need mount and namespace syscalls.

Limits that come with the rootless tier:

- Inner containers do not get enforced memory or CPU limits. The daemon has no
  cgroup delegation, so `docker run --memory` and similar caps do not bind.
- Networking goes through slirp4netns and storage falls back to fuse-overlayfs.
  Both are correct but slower than native Docker. Use the privileged tier for
  throughput or capacity comparisons.
- AppArmor confinement of inner containers is not supported in rootless mode.

### Privileged tier

`OC_DOCKER=privileged` runs the standard `dind` image with `privileged: true`.
It gives full fidelity: enforced resource limits on inner containers, native
overlay2 storage, and fast networking.

WARNING: the daemon API can start privileged inner containers, which is
host-root capability for an agent that can reach it. TLS protects the daemon
from other containers, not from the agent. Enable this tier only when a task
needs the extra fidelity.

## Terminal Tools

The image includes tmux, Vim, ripgrep, fzf, lazygit, tree, htop, jq, curl, fd,
less, openssh-client, and procps. It also includes the Docker CLI, the Buildx
plugin, and the Compose plugin; the daemon is optional and runs in a sidecar
container, see [Docker inside a session](#docker-inside-a-session). Run
`lazygit` inside the container to browse and
commit changes in the workspace. The checked-in tmux and Vim configurations are installed together
with TPM, Vundle, and their declared plugins during the image build. After
changing files under `tools/` or changing plugin declarations, run
`./oc update` to rebuild the changed layers.

Debian installs the `fd` binary as `fdfind`. The image adds an `fd` symlink.
The container does not receive host SSH keys. Use HTTPS remotes or mount keys
deliberately.

Interactive `./oc run` sessions start OpenCode in a tmux session named
`opencode`; `./pi run` uses a session named `pi`. Detaching drops you into a
shell in the same container; run `tmux new-session -A -s opencode opencode` (or
`tmux new-session -A -s pi pi`) from that shell to return to the agent, and
`exit` to end the disposable container. There is no persistent attach workflow
across containers.

When `$TMUX` is already set in your shell, `./oc run` and `./pi run` skip the
tmux session and run the agent directly, so an existing tmux session is not
nested. Use `--no-tmux` to always run directly (the agent exiting ends the
container), or `--tmux` to always use the tmux session. The flags must precede
the optional workspace path. If you run `./oc run` inside your own tmux
session, your tmux server must enable `set-clipboard` and `allow-passthrough`,
and run tmux 3.5a or newer, for Copy to reach the host clipboard; see
[Copying from OpenCode does not reach the clipboard](#copying-from-opencode-does-not-reach-the-clipboard).

## Verification

Run every check with one command:

```bash
bash tests/run_all.sh
```

The script runs the launcher tests and shell checks without a Docker daemon:

```bash
bash tests/test_runtime_paths.sh
bash tests/test_bootstrap.sh
bash tests/test_oc.sh
bash tests/test_pi.sh
bash tests/test_git_identity.sh
bash -n bootstrap oc pi tests/test_bootstrap.sh tests/test_oc.sh tests/test_pi.sh tests/test_runtime_paths.sh tests/test_git_identity.sh tests/run_all.sh tools/git/git-identity
git diff --check
```

With Docker available, validate the rendered Compose files and image:

```bash
docker compose config
docker compose --profile docker config
docker compose --profile docker-privileged config
./oc update
./oc version
./pi version
```

## Troubleshooting

### OpenCode's background service keeps restarting when two containers are open

OpenCode V2 registers its background service in
`~/.local/state/opencode/service.json`. Because `opencode_state_v2` is shared by
every container, two containers overwrite the same registration even though each
service listens on its own container loopback interface. Each service sees its
registration replaced, shuts down, and is restarted by its client, producing a
roughly five-second restart loop. The container itself stays running.

The checked-in `config/opencode/service.json` sets `"disabled": true`, so each container
runs a private server and never uses the shared registration. Restart existing
containers after pulling this change. If you re-enable the shared service, do
not run multiple containers concurrently.

### A fast update does not change system packages or the base image

`./oc update` rebuilds only the agent layer. Run `./oc update --full` to pull
the base image and reinstall all layers. Use it periodically for system
updates. A fast update also does not refresh uv while `UV_VERSION=latest`.

### Fancy characters render as underscores inside tmux

If the OpenCode logo or other non-ASCII characters show as `_` under
`./oc run`, the tmux client is running without a UTF-8 locale. The image sets
`ENV LANG=C.UTF-8` for this; if you still see underscores, rebuild the image
with `./oc update` so your image picks up that setting. As a one-off
workaround, run:

```bash
docker compose run --rm -e LANG=C.UTF-8 opencode tmux new-session -A -s opencode opencode
```

### OpenCode colors look dull inside the container tmux

OpenCode and Pi use 24-bit color when `COLORTERM` is `truecolor`. Docker
forwards `TERM` but not `COLORTERM`. Without it, the container tmux passes no
truecolor hint and the agents write 256-color approximations of their themes.

The Compose file sets `COLORTERM=truecolor` by default. To turn truecolor off,
set `COLORTERM=` in `.env`. This change needs no image rebuild: restart
`./oc run`.

If colors stay wrong, check the client inside the container:

```bash
printf '%s\n' "$COLORTERM"
tmux display -p '#{client_termfeatures}'
```

The second command must list `RGB`. If it does not, add this line to the tmux
configuration that runs outside the container:

```tmux
set -as terminal-features ',*:RGB'
```

The checked-in container tmux configuration also carries this line. Rebuild the
image with `./oc update` if your image predates it.

### Shift+Enter and Ctrl+Enter submit the prompt instead of inserting a newline

Legacy terminals send the same bytes for Enter and for Shift/Ctrl+Enter, and
tmux only forwards enhanced key sequences when explicitly enabled. The checked
in tmux configuration sets `extended-keys on` and
`terminal-features ',*:extkeys'` for this; rebuild the image with
`./oc update` so it picks up that change. This also requires a host terminal
that supports the kitty keyboard protocol or `modifyOtherKeys` (for example
Ghostty, kitty, Alacritty, iTerm2, or recent Windows Terminal; WezTerm needs
`config.enable_kitty_keyboard = true`). The `ctrl+j` key inserts a newline in
any terminal and works as a universal fallback.

### Copying from OpenCode does not reach the clipboard

> [!IMPORTANT]
> These host settings are required only when you run `./oc run` inside your
> own tmux session. If `./oc run` starts the container tmux session, the image
> handles the clipboard chain and the host needs no change.
>
> In a host tmux session, add both lines to your host `~/.tmux.conf`:
>
> ```tmux
> set -s set-clipboard on
> set -g allow-passthrough on
> ```
>
> Your host tmux must be 3.5a or newer. `set-clipboard on` alone is not
> enough: tmux 3.3 and newer drops OpenCode's wrapped sequence without
> `allow-passthrough on`, and tmux 3.4 and older absorbs the sequence even
> with `allow-passthrough on`.

OpenCode copies with the OSC 52 escape sequence, which the host terminal turns
into a clipboard update. A tmux server between OpenCode and the host terminal
must forward that sequence. By default, tmux sets `set-clipboard` to `external`
and drops OSC 52 from applications.

Two tmux behaviors make clipboard forwarding fail beyond `set-clipboard`:

- OpenCode treats any tmux version below 3.6 as legacy and wraps the clipboard
  sequence in a tmux pass-through (DCS) wrapper. tmux 3.3 and newer drop such
  sequences unless `allow-passthrough on` is set. Every tmux layer in the
  chain must unwrap the sequence, so nested tmux needs the setting on both
  layers. This is why copy works in a plain shell but fails inside tmux.
- tmux 3.4 and older absorb pass-through-wrapped clipboard sequences even with
  `set-clipboard on`. Run a host tmux of 3.5a or newer.

If `./oc run` starts the container tmux session, the checked in tmux
configuration already sets `set-clipboard on`, enables the `clipboard`
terminal feature, and sets `allow-passthrough on` for the wrapper. Rebuild
the image with `./oc update` and restart the session so the settings apply.

If you run `./oc run` inside your own tmux session, your tmux server is in
the chain. Apply the settings from the callout at the top of this section.
`./oc run` prints a warning when it detects a tmux server that does not forward
OSC 52. Verify inside tmux with:

```bash
tmux show -s set-clipboard   # expect: on
tmux show -g allow-passthrough   # expect: on
printf '\033]52;c;%s\007' "$(printf hello | base64)"  # then paste: hello
```

The host terminal must support OSC 52 (Windows Terminal does since v1.2;
VTE-based terminals such as GNOME Terminal do not).

### The rootless Docker sidecar fails to start

Check the daemon log:

```bash
docker compose --profile docker logs dind
```

Common causes:

- `kernel.unprivileged_userns_clone` is `0` or `user.max_user_namespaces` is
  `0`. Enable unprivileged user namespaces on the host.
- `/dev/net/tun` or `/dev/fuse` is missing in the host Docker environment.
- A host sandbox blocks `rootlesskit`. Ubuntu 24.04 and newer restrict
  unprivileged user namespaces by default. Install a `rootlesskit` AppArmor
  profile or use `OC_DOCKER=privileged` in `.env`.
