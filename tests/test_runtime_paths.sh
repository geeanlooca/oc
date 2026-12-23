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

assert_not_contains() {
    local file="$1"
    local unexpected="$2"
    if grep -Fq -- "$unexpected" "$ROOT/$file"; then
        printf '%s must not contain %s\n' "$file" "$unexpected" >&2
        exit 1
    fi
}

assert_contains Dockerfile '# syntax=docker/dockerfile:1'
assert_contains Dockerfile 'RUN --mount=type=cache,target=/var/cache/apt,sharing=locked'
assert_contains Dockerfile '--mount=type=cache,target=/var/lib/apt/lists,sharing=locked'
assert_contains Dockerfile 'RUN --mount=type=cache,target=/root/.npm,sharing=locked'
assert_contains Dockerfile 'ARG AGENT_REFRESH=0'
assert_contains Dockerfile 'ln -sf /usr/bin/fdfind /usr/local/bin/fd'
assert_contains Dockerfile '        curl \'
assert_contains Dockerfile '        fd-find \'
assert_contains Dockerfile '        jq \'
assert_contains Dockerfile '        less \'
assert_contains Dockerfile '        openssh-client \'
assert_contains Dockerfile '        procps \'
assert_contains Dockerfile 'mkdir -p /home/node/.config/opencode /home/node/.local/state /home/node/.local/share/opencode /home/node/.cache/opencode /home/node/.cache/uv'
assert_contains Dockerfile 'mkdir -p /home/node/.pi'
assert_contains Dockerfile 'chown -R node:node /home/node/.config /home/node/.local /home/node/.cache /home/node/.pi'
assert_contains Dockerfile 'ARG LAZYGIT_VERSION='
assert_contains Dockerfile 'lazygit_${LAZYGIT_VERSION}_linux_${lazygit_arch}.tar.gz'
assert_contains Dockerfile 'fzf'
assert_contains Dockerfile 'ripgrep'
assert_contains Dockerfile 'tmux'
assert_contains Dockerfile 'vim'
assert_contains Dockerfile 'COPY tools/tmux/tmux.conf /home/node/.config/tmux/tmux.conf'
assert_contains Dockerfile 'COPY tools/tmux/pi-session /usr/local/bin/pi-session'
assert_contains Dockerfile 'COPY tools/vim/.vimrc /home/node/.vimrc'
assert_contains Dockerfile 'COPY tools/git/git-identity /usr/local/bin/git-identity'
assert_contains Dockerfile 'ENTRYPOINT ["/usr/local/bin/git-identity"]'
assert_contains docker-compose.yml 'GIT_USER_NAME: ${GIT_USER_NAME:-}'
assert_contains docker-compose.yml 'GIT_USER_EMAIL: ${GIT_USER_EMAIL:-}'
assert_contains .env.example '# GIT_USER_NAME=Your Name'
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
assert_contains docker-compose.yml 'COLORTERM: ${COLORTERM-truecolor}'
assert_contains tools/tmux/tmux.conf "set -as terminal-features ',*:RGB'"
assert_contains docker-compose.yml 'opencode_state_v2:/home/node/.local/state'
assert_contains Dockerfile '@opencode/cli@${OPENCODE_VERSION}'
assert_contains Dockerfile 'ARG PI_VERSION=latest'
assert_contains Dockerfile '@earendil-works/pi-coding-agent@${PI_VERSION}'
assert_contains docker-compose.yml 'PI_VERSION: ${PI_VERSION:-latest}'
assert_contains docker-compose.yml 'source: ./config/opencode'
assert_contains docker-compose.yml 'target: /home/node/.config/opencode'
assert_contains docker-compose.yml 'target: /home/node/.config/opencode/skills'
assert_contains docker-compose.yml 'pi_data:/home/node/.pi'
assert_contains docker-compose.yml 'uv_cache:/home/node/.cache/uv'
assert_contains docker-compose.yml '  uv_cache:'
assert_contains docker-compose.yml 'source: ./config/pi/settings.json'
assert_contains docker-compose.yml 'target: /home/node/.pi/agent/settings.json'
assert_contains docker-compose.yml 'source: ./config/pi/extensions'
assert_contains docker-compose.yml 'target: /home/node/.pi/agent/extensions'
assert_contains docker-compose.yml 'source: ./config/pi/prompts'
assert_contains docker-compose.yml 'target: /home/node/.pi/agent/prompts'
assert_contains docker-compose.yml 'source: ./config/pi/themes'
assert_contains docker-compose.yml 'target: /home/node/.pi/agent/themes'
assert_contains docker-compose.yml 'source: ./config/skills'
assert_contains docker-compose.yml 'target: /home/node/.pi/agent/skills'
assert_contains docker-compose.yml 'command: pi-session'
assert_contains .env.example 'PI_VERSION=latest'
assert_contains docker-compose.yml 'opencode serve --hostname 0.0.0.0 --port 4096'
assert_contains Dockerfile '        docker-cli \'
assert_contains Dockerfile '        docker-buildx \'
assert_contains Dockerfile '        docker-compose \'
assert_contains docker-compose.yml 'image: docker:${DIND_VERSION:-29}-dind-rootless'
assert_contains docker-compose.yml 'image: docker:${DIND_VERSION:-29}-dind'
assert_contains docker-compose.yml 'profiles: ["docker"]'
assert_contains docker-compose.yml 'profiles: ["docker-privileged"]'
assert_contains docker-compose.yml 'privileged: true'
assert_contains docker-compose.yml 'DOCKER_TLS_SAN: DNS:dind'
assert_contains docker-compose.yml 'DOCKER_TLS_SAN: DNS:dind-privileged'
assert_contains docker-compose.yml 'dind_certs:/dind-certs:ro'
assert_contains docker-compose.yml 'dind_rootless_data:/home/rootless/.local/share/docker'
assert_contains docker-compose.yml 'dind_privileged_data:/var/lib/docker'
assert_contains .env.example 'OC_DOCKER=0'
assert_contains .env.example 'DIND_VERSION=29'
assert_contains config/opencode/service.json '"disabled": true'
assert_not_contains config/opencode/service.json '"password"'
if grep -Fq 'config/opencode/service.json' "$ROOT/.gitignore"; then
    printf 'config/opencode/service.json must be tracked, not ignored\n' >&2
    exit 1
fi

printf 'runtime path checks passed\n'
