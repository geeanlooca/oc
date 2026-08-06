#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

assert_contains() {
    local file="$1"
    local expected="$2"
    if ! grep -Fq "$expected" "$ROOT/$file"; then
        printf '%s is missing from %s\n' "$expected" "$file" >&2
        exit 1
    fi
}

assert_contains Dockerfile 'mkdir -p /home/node/.config/opencode /home/node/.local/state /home/node/.local/share/opencode /home/node/.cache/opencode'
assert_contains Dockerfile 'chown -R node:node /home/node/.config /home/node/.local /home/node/.cache'
assert_contains docker-compose.yml 'XDG_STATE_HOME: /home/node/.local/state'
assert_contains docker-compose.yml 'opencode_state:/home/node/.local/state'

printf 'runtime path checks passed\n'
