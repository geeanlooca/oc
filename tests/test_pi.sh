#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TEMP_DIR="$(mktemp -d)"
FAKE_BIN="$TEMP_DIR/bin"
FAKE_LOG="$TEMP_DIR/docker.log"
WORKSPACE="$TEMP_DIR/workspace"
mkdir -p "$FAKE_BIN" "$WORKSPACE"
SYMLINK="$TEMP_DIR/pi"
ln -s "$ROOT/pi" "$SYMLINK"
trap 'rm -rf "$TEMP_DIR"' EXIT

cat > "$FAKE_BIN/docker" <<'FAKE_DOCKER'
#!/usr/bin/env bash
set -euo pipefail
{
    printf 'WORKSPACE=%s\n' "${WORKSPACE-}"
    printf 'ARG=%s\n' "$@"
} > "$FAKE_DOCKER_LOG"
FAKE_DOCKER
chmod +x "$FAKE_BIN/docker"

cat > "$FAKE_BIN/tmux" <<'FAKE_TMUX'
#!/usr/bin/env bash
set -euo pipefail
case "$*" in
    *allow-passthrough*)
        if [[ "${FAKE_ALLOW_PASSTHROUGH:-on}" == unknown ]]; then
            exit 1
        fi
        printf 'allow-passthrough %s\n' "${FAKE_ALLOW_PASSTHROUGH:-on}"
        ;;
    *)
        printf 'set-clipboard %s\n' "${FAKE_SET_CLIPBOARD:-on}"
        ;;
esac
FAKE_TMUX
chmod +x "$FAKE_BIN/tmux"

assert_arg() {
    local expected="$1"
    if ! grep -Fxq "$expected" "$FAKE_LOG"; then
        printf 'missing argument: %s\n' "$expected" >&2
        cat "$FAKE_LOG" >&2
        exit 1
    fi
}

assert_not_arg() {
    local unexpected="$1"
    if grep -Fxq "$unexpected" "$FAKE_LOG"; then
        printf 'unexpected argument: %s\n' "$unexpected" >&2
        cat "$FAKE_LOG" >&2
        exit 1
    fi
}

assert_arg_prefix() {
    local expected_prefix="$1"
    if ! grep -Fq -- "$expected_prefix" "$FAKE_LOG"; then
        printf 'missing argument prefix: %s\n' "$expected_prefix" >&2
        cat "$FAKE_LOG" >&2
        exit 1
    fi
}

run_pi() {
    : > "$FAKE_LOG"
    FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" env -u TMUX PATH="$FAKE_BIN:$PATH" "$ROOT/pi" "$@"
}

run_pi_in_tmux() {
    : > "$FAKE_LOG"
    FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" TMUX="/tmp/tmux-1000/default,123,0" PATH="$FAKE_BIN:$PATH" "$ROOT/pi" "$@"
}

run_pi_in_tmux_with_clipboard() {
    local setting="$1"
    local passthrough="${2:-on}"
    shift 2
    : > "$FAKE_LOG"
    FAKE_DOCKER_LOG="$FAKE_LOG" FAKE_SET_CLIPBOARD="$setting" \
        FAKE_ALLOW_PASSTHROUGH="$passthrough" WORKSPACE="$WORKSPACE" \
        TMUX="/tmp/tmux-1000/default,123,0" PATH="$FAKE_BIN:$PATH" \
        "$ROOT/pi" "$@" 2> "$TEMP_DIR/stderr"
}

assert_stderr_contains() {
    local expected="$1"
    if ! grep -Fq -- "$expected" "$TEMP_DIR/stderr"; then
        printf 'missing stderr text: %s\n' "$expected" >&2
        cat "$TEMP_DIR/stderr" >&2
        exit 1
    fi
}

assert_stderr_lacks() {
    local unexpected="$1"
    if grep -Fq -- "$unexpected" "$TEMP_DIR/stderr"; then
        printf 'unexpected stderr text: %s\n' "$unexpected" >&2
        cat "$TEMP_DIR/stderr" >&2
        exit 1
    fi
}

run_linked_pi_from_workspace() {
    : > "$FAKE_LOG"
    (
        cd "$WORKSPACE"
        FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" PATH="$FAKE_BIN:$PATH" "$SYMLINK" "$@"
    )
}

run_linked_pi_without_workspace() {
    : > "$FAKE_LOG"
    (
        cd "$WORKSPACE"
        FAKE_DOCKER_LOG="$FAKE_LOG" PATH="$FAKE_BIN:$PATH" env -u WORKSPACE "$SYMLINK" "$@"
    )
}

run_pi run "$WORKSPACE" --print "hello"
assert_arg "WORKSPACE=$WORKSPACE"
assert_arg "ARG=compose"
assert_arg "ARG=run"
assert_arg "ARG=--rm"
assert_arg "ARG=pi"
assert_arg "ARG=pi-session"
assert_arg "ARG=--print"
assert_arg "ARG=hello"

run_pi run --no-tmux "$WORKSPACE" --print "hello"
assert_arg "WORKSPACE=$WORKSPACE"
assert_arg "ARG=--rm"
assert_arg "ARG=pi"
assert_arg "ARG=--print"
assert_arg "ARG=hello"
assert_not_arg "ARG=pi-session"

run_pi run --tmux "$WORKSPACE"
assert_arg "ARG=pi"
assert_arg "ARG=pi-session"

run_pi_in_tmux run "$WORKSPACE"
assert_arg "ARG=pi"
assert_not_arg "ARG=pi-session"

run_pi_in_tmux run --tmux "$WORKSPACE"
assert_arg "ARG=pi"
assert_arg "ARG=pi-session"

run_pi_in_tmux run --no-tmux "$WORKSPACE"
assert_arg "ARG=pi"
assert_not_arg "ARG=pi-session"

run_pi_in_tmux_with_clipboard external on run "$WORKSPACE"
assert_arg "ARG=pi"
assert_not_arg "ARG=pi-session"
assert_stderr_contains "tmux set -s set-clipboard on"

run_pi_in_tmux_with_clipboard on on run "$WORKSPACE"
assert_arg "ARG=pi"
assert_stderr_lacks "WARNING"

run_pi_in_tmux_with_clipboard on off run "$WORKSPACE"
assert_arg "ARG=pi"
assert_stderr_contains "tmux set -g allow-passthrough on"

run_pi_in_tmux_with_clipboard on unknown run "$WORKSPACE"
assert_arg "ARG=pi"
assert_stderr_lacks "WARNING"

run_pi update 0.85.0
assert_arg "ARG=build"
assert_arg "ARG=--build-arg"
assert_arg_prefix "ARG=AGENT_REFRESH="
assert_arg "ARG=PI_VERSION=0.85.0"
assert_not_arg "ARG=--pull"
assert_not_arg "ARG=--no-cache"

run_pi update
assert_arg "ARG=build"
assert_arg_prefix "ARG=AGENT_REFRESH="
assert_not_arg "ARG=--pull"
assert_not_arg "ARG=--no-cache"

run_pi update --full 0.85.0
assert_arg "ARG=build"
assert_arg "ARG=--pull"
assert_arg "ARG=--no-cache"
assert_arg "ARG=PI_VERSION=0.85.0"

run_pi update --full
assert_arg "ARG=build"
assert_arg "ARG=--pull"
assert_arg "ARG=--no-cache"

run_pi version
assert_arg "ARG=--no-deps"
assert_arg "ARG=pi"
assert_arg "ARG=sh"
assert_arg "ARG=-c"
assert_arg_prefix "ARG=for tool in opencode pi uv"

rm -f "$FAKE_LOG"
FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$TEMP_DIR/missing" PATH="$FAKE_BIN:$PATH" "$ROOT/pi" version
assert_arg "WORKSPACE=$ROOT/workspace"

run_linked_pi_from_workspace run .
assert_arg "WORKSPACE=$WORKSPACE"
assert_arg "ARG=$ROOT/docker-compose.yml"
assert_arg "ARG=$ROOT"

run_linked_pi_without_workspace
assert_arg "WORKSPACE=$WORKSPACE"

rm -f "$FAKE_LOG"
if FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" PATH="$FAKE_BIN:$PATH" "$ROOT/pi" run "$TEMP_DIR/missing"; then
    printf 'missing workspace was accepted\n' >&2
    exit 1
fi
if [[ -e "$FAKE_LOG" ]]; then
    printf 'docker was invoked for a missing workspace\n' >&2
    exit 1
fi

rm -f "$FAKE_LOG"
if FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" PATH="$FAKE_BIN:$PATH" \
    "$ROOT/pi" update --bad >/dev/null 2>&1; then
    printf 'unknown update flag was accepted\n' >&2
    exit 1
fi
if [[ -e "$FAKE_LOG" ]]; then
    printf 'docker was invoked for an unknown update flag\n' >&2
    exit 1
fi

printf 'pi launcher tests passed\n'
