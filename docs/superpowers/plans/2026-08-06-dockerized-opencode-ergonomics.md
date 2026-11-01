# Dockerized OpenCode Ergonomics Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the Dockerized OpenCode wrapper safely mount one selected workspace, preserve OpenCode state, and provide a one-command image upgrade workflow.

**Architecture:** Keep OpenCode and system tools in a reproducible Docker image. Mount only the selected workspace plus editable config, persist OpenCode state/data/cache in named volumes, and use a small host-side `oc` launcher for validated daily commands and explicit image updates.

**Tech Stack:** Dockerfile, Docker Compose, Bash, npm, Python/pipx/uv, Markdown.

## Global Constraints

- The default workspace is `${WORKSPACE:-./workspace}`; the wrapper repository must not be mounted as the project workspace by default.
- Normal `run` and `web` commands must reuse the built image without rebuilding it.
- `update` must perform the explicit image rebuild with `--pull --no-cache`.
- OpenCode's version is controlled by `OPENCODE_VERSION`.
- OpenCode config remains editable from `config/`.
- Sessions, authentication, runtime state, and caches survive `docker compose run --rm`.
- The web service binds to `127.0.0.1` on the host by default.
- Do not commit credentials or `.env` contents.
- Do not commit changes unless the user explicitly requests a commit.

---

## File Map

- Modify: `Dockerfile` - fix the build, install the requested OpenCode version, and run the application as the image's non-root user.
- Modify: `docker-compose.yml` - make workspace selection real, persist state/data/cache, configure the non-root home, tag the image, and bind web locally.
- Create: `.dockerignore` - keep source control metadata, secrets, node modules, and local workspace data out of the build context.
- Create: `.gitignore` - ignore local environment and default workspace contents.
- Create: `.env.example` - document non-secret Compose defaults and the version control point.
- Create: `workspace/.gitkeep` - provide a safe empty default workspace.
- Create: `oc` - validate workspace arguments and expose `run`, `web`, `update`, and `version` commands.
- Create: `tests/test_runtime_paths.sh` - verify writable and persistent XDG runtime paths.
- Modify: `README.md` - document setup, workflows, upgrades, persistence, reset, and troubleshooting.
- Create: `docs/superpowers/specs/2026-08-06-dockerized-opencode-ergonomics-design.md` - approved design record.
- Create: `docs/superpowers/plans/2026-08-06-dockerized-opencode-ergonomics.md` - this implementation plan.

### Task 1: Make the Image Reproducible and Non-Root

**Files:**
- Modify: `Dockerfile:7-42`

**Interfaces:**
- Consumes: build argument `OPENCODE_VERSION`, defaulting to `latest`.
- Produces: local image contents with `opencode`, `openspec`, `uv`, optional custom CA certificates, and a usable `/home/node` runtime home.

- [ ] **Step 1: Fix the existing package-install continuation lines**

  Remove trailing spaces after the backslashes in the `apt-get` command so
  every intended package and the cleanup/pipx commands are part of one valid
  `RUN` instruction.

- [ ] **Step 2: Keep the OpenCode version at the image boundary**

  Keep the existing build argument and install command in this form:

  ```dockerfile
  ARG OPENCODE_VERSION=latest
  RUN npm install -g opencode-ai@${OPENCODE_VERSION} \
      && npm install -g @fission-ai/openspec@latest
  ```

  Add an image label using the same argument so `docker image inspect` can show
  which OpenCode version was built.

- [ ] **Step 3: Configure the non-root runtime home**

  Set `HOME=/home/node`, keep `/opt/venv/bin` and the `uv` executable on `PATH`,
  set `WORKDIR /workspace`, and finish the Dockerfile with `USER node`. Build
  operations remain root-owned; only the application session runs as `node`.

- [ ] **Step 4: Run static Dockerfile checks**

  Run:

  ```bash
  git diff --check
  ```

  Expected: no whitespace errors in the Dockerfile. If Docker is installed,
  run `docker build --no-cache --build-arg OPENCODE_VERSION=latest -t oc-box:local .`
  and expect a successful image build.

### Task 2: Make Compose Selective and Persistent

**Files:**
- Modify: `docker-compose.yml:16-75`

**Interfaces:**
- Consumes: `WORKSPACE`, `OPENCODE_VERSION`, and `OPENCODE_WEB_PORT` Compose variables.
- Produces: `opencode` and `opencode-web` services using image `oc-box:local`, config bind mount, data volume, and cache volume.

- [ ] **Step 1: Add the image name and build argument**

  Add `image: oc-box:local` and pass the Compose value into the build:

  ```yaml
  image: oc-box:local
  build:
    context: .
    dockerfile: Dockerfile
    args:
      OPENCODE_VERSION: ${OPENCODE_VERSION:-latest}
  ```

- [ ] **Step 2: Replace the accidental repository mount**

  Replace `- ./:/workspace` with a typed bind mount whose source is
  `${WORKSPACE:-./workspace}` and whose target is `/workspace`. Keep the
  config bind mount, but target `/home/node/.config/opencode`.

- [ ] **Step 3: Persist state, data, and cache under the non-root home**

  Mount `opencode_data` at `/home/node/.local/share/opencode`,
  `opencode_state` at `/home/node/.local/state`, and `opencode_cache` at
  `/home/node/.cache/opencode`. Set `HOME`, `XDG_CONFIG_HOME`,
  `XDG_DATA_HOME`, `XDG_STATE_HOME`, `XDG_CACHE_HOME`, and
  `OPENCODE_CONFIG_DIR` consistently with those paths.

- [ ] **Step 4: Remove the ineffective runtime certificate mount**

  Keep the certificate copied and trusted during image build. Remove the raw
  certificate bind mount from Compose, because mounting the file does not rerun
  `update-ca-certificates`; document that certificate changes require a rebuild.

- [ ] **Step 5: Bind web access locally and harden the service**

  Change the host mapping to:

  ```yaml
  - "127.0.0.1:${OPENCODE_WEB_PORT:-4096}:4096"
  ```

  Add `init: true`, `cap_drop: [ALL]`, and
  `security_opt: [no-new-privileges:true]` to the shared service defaults.

- [ ] **Step 6: Run Compose interpolation checks**

  Run:

  ```bash
  WORKSPACE=/tmp/example-project docker compose config
  ```

  Expected: the rendered workspace source is `/tmp/example-project`, the
  config target is under `/home/node`, all three named volumes are present, and the
  web port starts with `127.0.0.1:`. Run again without `WORKSPACE` and expect
  the source to be `./workspace` resolved from the repository.

### Task 3: Add the Launcher and Local Defaults

**Files:**
- Create: `oc`
- Create: `.dockerignore`
- Create: `.gitignore`
- Create: `.env.example`
- Create: `workspace/.gitkeep`

**Interfaces:**
- Consumes: `./oc run [workspace] [opencode args...]`, `./oc web [workspace]`,
  `./oc update [version]`, and `./oc version`.
- Produces: validated `docker compose` invocations rooted at the wrapper
  repository, with `WORKSPACE` exported as an absolute directory path.

- [ ] **Step 1: Write launcher validation cases before implementation**

  Define these observable cases for a fake `docker` executable placed first in
  `PATH`:

  - `./oc run workspace` invokes `docker compose ... run --rm opencode` and
    passes an absolute `WORKSPACE`.
  - `./oc web workspace` invokes `docker compose ... run --rm --service-ports opencode-web`.
  - `./oc update 1.2.3` invokes `docker compose ... build --pull --no-cache`
    with `--build-arg OPENCODE_VERSION=1.2.3`.
  - `./oc version` invokes `docker compose ... run --rm --no-deps opencode opencode --version`.
  - A missing workspace exits non-zero and prints the expected path without
    invoking Docker.

- [ ] **Step 2: Implement the Bash launcher**

  Use `set -euo pipefail`, derive the repository root from `${BASH_SOURCE[0]}`,
  resolve relative workspace paths from that root, and validate `[[ -d ... ]]`.
  Export `WORKSPACE` and invoke Compose with `-f "$ROOT/docker-compose.yml"`
  and `--project-directory "$ROOT"`. Keep command dispatch explicit and print
  usage for unknown commands. Pass additional arguments after `run` through to
  the `opencode` service.

- [ ] **Step 3: Add safe defaults and ignore rules**

  Add `.env.example` with `OPENCODE_VERSION=latest` and
  `OPENCODE_WEB_PORT=4096`, without provider credentials. `.gitignore` must
  contain `.env`, `workspace/*`, and `!workspace/.gitkeep`. `.dockerignore`
  must contain `.git`, `.env`, `.env.*`, `node_modules`,
  `config/node_modules`, `workspace`, and `docs/superpowers`; it must not
  exclude `certs/`.

- [ ] **Step 4: Verify the launcher without Docker**

  Run:

  ```bash
  bash -n oc
  ./oc unknown-command
  ```

  Expected: syntax check passes; the unknown command exits non-zero and shows
  usage. Use a temporary fake `docker` executable to assert the five command
  cases from Step 1 without requiring a Docker daemon.

### Task 4: Document the Lifecycle and Verify the Integrated Setup

**Files:**
- Modify: `README.md`

**Interfaces:**
- Consumes: the `oc` launcher commands and Compose volume/image names.
- Produces: a complete setup and operations guide that distinguishes image,
  container, bind-mounted workspace/config, and named-volume persistence.

- [ ] **Step 1: Replace the placeholder README**

  Document prerequisites, `.env` setup, initial image build, and these daily
  commands:

  ```bash
  ./oc run /absolute/path/to/project
  ./oc web /absolute/path/to/project
  WORKSPACE=../project ./oc run
  ./oc version
  ```

- [ ] **Step 2: Document the one-time upgrade workflow**

  Explain that `docker compose run --rm` removes a container, not the image or
  named volumes. Explain that changes made by running `npm install -g` or an
  OpenCode self-updater inside a disposable container disappear. Document:

  ```bash
  ./oc update
  ./oc update 1.2.3
  ```

  State that normal runs do not upgrade or rebuild OpenCode, and that setting a
  version in `.env` is the reproducible option for future image rebuilds.

- [ ] **Step 3: Document persistence and reset commands**

  Explain that `config/` is host-persistent, `opencode_data` stores sessions and
  auth, `opencode_state` stores OpenCode/Bun runtime state,
  `opencode_cache` stores downloaded runtime/plugin data, and
  `docker compose down -v` deletes named state. Include the generated volume
  name and a warning before destructive reset.

- [ ] **Step 4: Run the final verification suite**

  Run:

  ```bash
  bash tests/test_runtime_paths.sh
  bash tests/test_oc.sh
  bash -n oc tests/test_oc.sh tests/test_runtime_paths.sh
  git diff --check
  docker compose config
  docker compose build --pull --no-cache --build-arg OPENCODE_VERSION=latest
  ./oc version
  ```

  Expected: syntax, whitespace, Compose rendering, image build, and version
  reporting all succeed. If Docker is unavailable, record that limitation and
  still run the shell and diff checks; do not claim the Docker checks passed.

- [ ] **Step 5: Inspect the final diff for scope and secrets**

  Run `git status --short` and `git diff -- Dockerfile docker-compose.yml
  README.md .dockerignore .gitignore .env.example oc`. Confirm no `.env`, API
  key, unrelated user change, or full-host bind mount was added. Do not commit
  unless explicitly requested.
