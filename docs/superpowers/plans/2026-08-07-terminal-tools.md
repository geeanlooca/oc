# Terminal Tools Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Install and configure tmux, Vim, ripgrep, and fzf in the image, install the declared editor plugins, and run interactive OpenCode sessions through disposable tmux sessions.

**Architecture:** Extend the existing non-root Docker image with Debian terminal packages and build-time-installed TPM/Vundle plugins. Bake `tools/tmux/tmux.conf` and `tools/vim/.vimrc` into `/home/node`; change only the interactive Compose command to start a fixed `opencode` tmux session, leaving web sessions unchanged.

**Tech Stack:** Dockerfile, Docker Compose, Bash, tmux, Vim/Vundle, TPM, shell tests, Markdown.

## Global Constraints

- Interactive sessions remain `docker compose run --rm` and are disposable.
- Detaching from tmux ends the foreground client; the tmux session does not survive container removal.
- Configs and plugins are baked into the image; `./oc update` is required after config or plugin changes.
- The application continues to run as the non-root `node` user with existing security settings.
- Do not add host mounts for terminal configuration or plugin directories.
- Do not commit credentials, `.env` contents, or unrelated worktree changes.

---

## File Map

- Modify: `Dockerfile` - install packages, copy terminal configs, clone TPM/Vundle, install plugins, and set ownership.
- Modify: `docker-compose.yml` - run the interactive service through tmux.
- Modify: `tests/test_runtime_paths.sh` - assert image package/config/plugin setup.
- Modify: `tests/test_oc.sh` - assert the tmux command is passed to the interactive service while web/version behavior remains intact.
- Modify: `README.md` - document terminal tools, plugin rebuilds, and disposable tmux behavior.
- Create: `docs/superpowers/specs/2026-08-07-terminal-tools-design.md` - approved design record.

### Task 1: Add Image Packages and Configurations

**Files:**
- Modify: `Dockerfile`
- Test: `tests/test_runtime_paths.sh`

**Interfaces:**
- Consumes: `tools/tmux/tmux.conf` and `tools/vim/.vimrc` from the build context.
- Produces: `/usr/bin/tmux`, `/usr/bin/vim`, `/usr/bin/rg`, `/usr/bin/fzf`, `/home/node/.config/tmux/tmux.conf`, and `/home/node/.vimrc`.

- [ ] **Step 1: Add failing static assertions**

  Add assertions for the four apt package names, both `COPY` destinations, and ownership of `/home/node/.config`, `/home/node/.vim`, and `/home/node/.tmux`.

- [ ] **Step 2: Run the focused test and verify failure**

  Run `bash tests/test_runtime_paths.sh`.
  Expected: failure naming the first missing terminal package or destination.

- [ ] **Step 3: Install packages and copy configs**

  Add `fzf`, `ripgrep`, `tmux`, and `vim` to the existing `apt-get install` list. Before switching to `USER node`, create `/home/node/.config/tmux`, `/home/node/.vim`, and `/home/node/.tmux`, copy the checked-in configs into their destinations, and recursively chown those paths to `node:node`.

- [ ] **Step 4: Run the focused test and verify success**

  Run `bash tests/test_runtime_paths.sh`.
  Expected: all runtime path and terminal setup assertions pass.

### Task 2: Install TPM, Vundle, and Declared Plugins

**Files:**
- Modify: `Dockerfile`
- Modify: `tests/test_runtime_paths.sh`

**Interfaces:**
- Consumes: the configs and terminal programs produced by Task 1.
- Produces: `/home/node/.tmux/plugins/tpm`, `/home/node/.vim/bundle/Vundle.vim`, and the plugins declared by `.vimrc` and `tmux.conf`.

- [ ] **Step 1: Add failing plugin setup assertions**

  Assert the Dockerfile clones `tmux-plugins/tpm` and `VundleVim/Vundle.vim`, invokes Vim with `+PluginInstall`, invokes TPM's `install_plugins` script, and chowns the plugin paths.

- [ ] **Step 2: Run the focused test and verify failure**

  Run `bash tests/test_runtime_paths.sh`.
  Expected: failure for missing plugin-manager setup.

- [ ] **Step 3: Add build-time plugin installation**

  Clone TPM and Vundle as root into the node home, copy configs before installation, then run Vundle headlessly with `vim -Nu /home/node/.vimrc -n -es +PluginInstall +qall` as the `node` user or through an equivalent ownership-safe command. Run TPM's `/home/node/.tmux/plugins/tpm/bin/install_plugins` script with `HOME=/home/node`, then chown the complete plugin/config tree to `node:node`.

- [ ] **Step 4: Run the focused test and verify success**

  Run `bash tests/test_runtime_paths.sh`.
  Expected: package, config, manager, and plugin-install assertions pass.

### Task 3: Run Interactive OpenCode Through tmux

**Files:**
- Modify: `docker-compose.yml`
- Modify: `tests/test_oc.sh`

**Interfaces:**
- Consumes: the `tmux` executable and config from Tasks 1-2.
- Produces: interactive invocations that execute `tmux new-session -A -s opencode opencode [arguments...]`, while web/version invocations retain their current commands.

- [ ] **Step 1: Define the expected command assertion**

  Update the fake-Docker launcher test so an interactive `run` invocation asserts `tmux`, `new-session`, `-A`, `-s`, `opencode`, and the OpenCode command are present. Keep assertions for `web`, `update`, and `version` unchanged.

- [ ] **Step 2: Run the launcher test and verify failure**

  Run `bash tests/test_oc.sh`.
  Expected: failure because the Compose service does not yet pass the tmux command.

- [ ] **Step 3: Wrap interactive OpenCode without losing argument forwarding**

  Set the default `opencode` service command to `tmux new-session -A -s opencode opencode` and update the launcher’s interactive invocation so user arguments are placed after the inner `opencode` command rather than being interpreted as tmux arguments. Leave `opencode-web` using `opencode web --port 4096 --hostname 0.0.0.0`.

- [ ] **Step 4: Run the launcher test and verify success**

  Run `bash tests/test_oc.sh`.
  Expected: launcher and tmux command assertions pass.

### Task 4: Document and Integrate Verification

**Files:**
- Modify: `README.md`
- Test: `tests/test_runtime_paths.sh`, `tests/test_oc.sh`

**Interfaces:**
- Consumes: the image and Compose behavior from Tasks 1-3.
- Produces: operational documentation and a verified repository change.

- [ ] **Step 1: Document the installed tools and rebuild requirement**

  Add a concise section explaining that tmux, Vim, ripgrep, fzf, TPM, Vundle, and declared plugins are installed in the image. State that changes to `tools/` or plugin declarations require `./oc update`.

- [ ] **Step 2: Document disposable tmux behavior**

  Explain that `./oc run` starts OpenCode in the `opencode` tmux session, standard tmux detachment applies, and detaching ends the disposable container. State that the session is not preserved and there is intentionally no persistent attach workflow.

- [ ] **Step 3: Run all static checks**

  Run `bash tests/test_runtime_paths.sh`, `bash tests/test_oc.sh`, `bash -n oc tests/test_oc.sh tests/test_runtime_paths.sh`, and `git diff --check`.
  Expected: all commands succeed.

- [ ] **Step 4: Render Compose configuration**

  Run `docker compose config` when Docker Compose is available.
  Expected: the rendered interactive service contains the tmux command and the web service remains unchanged. If Docker is unavailable, report that limitation without claiming this check passed.

- [ ] **Step 5: Build and smoke-test the image when Docker is available**

  Run `./oc update` followed by `./oc version`.
  Expected: the build completes, plugin installation succeeds, and the version command reports OpenCode's installed version. Do not claim these checks passed if Docker is unavailable.
