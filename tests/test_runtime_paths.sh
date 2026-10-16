#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

assert_contains() {
    local file="$1"
    local expected="$2"
    if ! grep -Fq -- "$expected" "$ROOT/$file"; then
        printf '%s is missing from %s\n' "$expected" "$file" >&2
        exit 1
    fi
}

assert_contains Dockerfile 'mkdir -p /home/node/.config/opencode /home/node/.local/state /home/node/.local/share/opencode /home/node/.cache/opencode'
assert_contains Dockerfile 'chown -R node:node /home/node/.config /home/node/.local /home/node/.cache'
assert_contains Dockerfile 'fzf'
assert_contains Dockerfile 'ripgrep'
assert_contains Dockerfile 'tmux'
assert_contains Dockerfile 'vim'
assert_contains Dockerfile 'COPY tools/tmux/tmux.conf /home/node/.config/tmux/tmux.conf'
assert_contains Dockerfile 'COPY tools/vim/.vimrc /home/node/.vimrc'
assert_contains Dockerfile 'tmux-plugins/tpm.git'
assert_contains Dockerfile 'VundleVim/Vundle.vim.git'
assert_contains Dockerfile "-c 'PluginInstall!'"
assert_contains Dockerfile '/home/node/.tmux/plugins/tpm/bin/install_plugins'
assert_contains Dockerfile 'chown -R node:node /home/node/.config/tmux /home/node/.tmux /home/node/.vim /home/node/.vimrc'
assert_contains Dockerfile 'ARG UV_VERSION=latest'
assert_contains Dockerfile 'PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin pipx install "$uv_spec"'
assert_contains Dockerfile 'runuser -u node -- env HOME=/home/node uv --version'
assert_contains docker-compose.yml 'UV_VERSION: ${UV_VERSION:-latest}'
assert_contains .env.example 'UV_VERSION=latest'
assert_contains docker-compose.yml 'XDG_STATE_HOME: /home/node/.local/state'
assert_contains docker-compose.yml 'opencode_state:/home/node/.local/state'

printf 'runtime path checks passed\n'
