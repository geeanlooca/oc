#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TEMP_DIR="$(mktemp -d)"
FAKE_BIN="$TEMP_DIR/bin"
FAKE_LOG="$TEMP_DIR/docker.log"
WORKSPACE="$TEMP_DIR/workspace"
mkdir -p "$FAKE_BIN" "$WORKSPACE"
SYMLINK="$TEMP_DIR/oc"
ln -s "$ROOT/oc" "$SYMLINK"
trap 'rm -rf "$TEMP_DIR"' EXIT

cat > "$FAKE_BIN/docker" <<'FAKE_DOCKER'
#!/usr/bin/env bash
set -euo pipefail
{
    printf 'CALL\n'
    printf 'WORKSPACE=%s\n' "${WORKSPACE-}"
    printf 'ARG=%s\n' "$@"
} >> "$FAKE_DOCKER_LOG"
if [[ -n "${FAKE_DOCKER_FAIL_ARG:-}" ]]; then
    for arg in "$@"; do
        if [[ "$arg" == "$FAKE_DOCKER_FAIL_ARG" ]]; then
            exit 1
        fi
    done
fi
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

call_args() {
    local call="$1"
    awk -v call="$call" '/^CALL$/{n++; next} n==call' "$FAKE_LOG"
}

assert_call_arg() {
    local call="$1" expected="$2"
    if ! call_args "$call" | grep -Fxq -- "$expected"; then
        printf 'missing argument in call %s: %s\n' "$call" "$expected" >&2
        cat "$FAKE_LOG" >&2
        exit 1
    fi
}

assert_call_count() {
    local expected="$1" actual
    actual="$(grep -c '^CALL$' "$FAKE_LOG" || true)"
    if [[ "$actual" != "$expected" ]]; then
        printf 'expected %s docker call(s), saw %s\n' "$expected" "$actual" >&2
        cat "$FAKE_LOG" >&2
        exit 1
    fi
}

run_oc() {
    : > "$FAKE_LOG"
    FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" OC_DOCKER=0 env -u TMUX PATH="$FAKE_BIN:$PATH" "$ROOT/oc" "$@"
}

run_oc_in_tmux() {
    : > "$FAKE_LOG"
    FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" OC_DOCKER=0 TMUX="/tmp/tmux-1000/default,123,0" PATH="$FAKE_BIN:$PATH" "$ROOT/oc" "$@"
}

run_oc_with_docker() {
    local tier="$1"
    shift
    : > "$FAKE_LOG"
    FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" OC_DOCKER="$tier" env -u TMUX PATH="$FAKE_BIN:$PATH" "$ROOT/oc" "$@"
}

run_oc_in_tmux_with_clipboard() {
    local setting="$1"
    local passthrough="${2:-on}"
    shift 2
    : > "$FAKE_LOG"
    FAKE_DOCKER_LOG="$FAKE_LOG" FAKE_SET_CLIPBOARD="$setting" \
        FAKE_ALLOW_PASSTHROUGH="$passthrough" WORKSPACE="$WORKSPACE" OC_DOCKER=0 \
        TMUX="/tmp/tmux-1000/default,123,0" PATH="$FAKE_BIN:$PATH" \
        "$ROOT/oc" "$@" 2> "$TEMP_DIR/stderr"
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

run_linked_oc_from_workspace() {
    : > "$FAKE_LOG"
    (
        cd "$WORKSPACE"
        FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" OC_DOCKER=0 PATH="$FAKE_BIN:$PATH" "$SYMLINK" "$@"
    )
}

run_linked_oc_without_workspace() {
    : > "$FAKE_LOG"
    (
        cd "$WORKSPACE"
        FAKE_DOCKER_LOG="$FAKE_LOG" OC_DOCKER=0 PATH="$FAKE_BIN:$PATH" env -u WORKSPACE "$SYMLINK" "$@"
    )
}

run_oc run "$WORKSPACE" opencode run "hello"
assert_arg "WORKSPACE=$WORKSPACE"
assert_arg "ARG=compose"
assert_arg "ARG=run"
assert_arg "ARG=--rm"
assert_arg "ARG=opencode"
assert_arg "ARG=oc-session"
assert_arg "ARG=opencode"
assert_arg "ARG=run"
assert_arg "ARG=hello"

run_oc run --no-tmux "$WORKSPACE" opencode run "hello"
assert_arg "WORKSPACE=$WORKSPACE"
assert_arg "ARG=--rm"
assert_arg "ARG=opencode"
assert_arg "ARG=run"
assert_arg "ARG=hello"
assert_not_arg "ARG=oc-session"

run_oc run --tmux "$WORKSPACE"
assert_arg "ARG=opencode"
assert_arg "ARG=oc-session"

run_oc_in_tmux run "$WORKSPACE"
assert_arg "ARG=opencode"
assert_not_arg "ARG=oc-session"

run_oc_in_tmux run --tmux "$WORKSPACE"
assert_arg "ARG=opencode"
assert_arg "ARG=oc-session"

run_oc_in_tmux run --no-tmux "$WORKSPACE"
assert_arg "ARG=opencode"
assert_not_arg "ARG=oc-session"

run_oc run -c
assert_arg "WORKSPACE=$WORKSPACE"
assert_arg "ARG=oc-session"
assert_arg "ARG=-c"

run_oc run --no-tmux -c
assert_arg "WORKSPACE=$WORKSPACE"
assert_arg "ARG=opencode"
assert_arg "ARG=-c"
assert_not_arg "ARG=oc-session"

run_oc run "$WORKSPACE" -c
assert_arg "WORKSPACE=$WORKSPACE"
assert_arg "ARG=oc-session"
assert_arg "ARG=-c"

run_oc_in_tmux run -c
assert_arg "ARG=opencode"
assert_arg "ARG=-c"
assert_not_arg "ARG=oc-session"

run_oc_in_tmux_with_clipboard external on run "$WORKSPACE"
assert_arg "ARG=opencode"
assert_not_arg "ARG=oc-session"
assert_stderr_contains "tmux set -s set-clipboard on"

run_oc_in_tmux_with_clipboard on on run "$WORKSPACE"
assert_arg "ARG=opencode"
assert_stderr_lacks "WARNING"

run_oc_in_tmux_with_clipboard on off run "$WORKSPACE"
assert_arg "ARG=opencode"
assert_stderr_contains "tmux set -g allow-passthrough on"

run_oc_in_tmux_with_clipboard on unknown run "$WORKSPACE"
assert_arg "ARG=opencode"
assert_stderr_lacks "WARNING"

run_oc web "$WORKSPACE"
assert_arg "ARG=--service-ports"
assert_arg "ARG=opencode-web"

run_oc update 2.0.31
assert_arg "ARG=build"
assert_arg "ARG=--build-arg"
assert_arg_prefix "ARG=AGENT_REFRESH="
assert_arg "ARG=OPENCODE_VERSION=2.0.31"
assert_not_arg "ARG=--pull"
assert_not_arg "ARG=--no-cache"

run_oc update
assert_arg "ARG=build"
assert_arg_prefix "ARG=AGENT_REFRESH="
assert_not_arg "ARG=OPENCODE_VERSION=2.0.31"
assert_not_arg "ARG=--pull"
assert_not_arg "ARG=--no-cache"

run_oc update --full 2.0.31
assert_arg "ARG=build"
assert_arg "ARG=--pull"
assert_arg "ARG=--no-cache"
assert_arg "ARG=OPENCODE_VERSION=2.0.31"

run_oc update --full
assert_arg "ARG=build"
assert_arg "ARG=--pull"
assert_arg "ARG=--no-cache"

run_oc version
assert_arg "ARG=--no-deps"
assert_arg "ARG=opencode"
assert_arg "ARG=sh"
assert_arg "ARG=-c"
assert_arg_prefix "ARG=for tool in opencode pi uv"

rm -f "$FAKE_LOG"
FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$TEMP_DIR/missing" PATH="$FAKE_BIN:$PATH" "$ROOT/oc" version
assert_arg "WORKSPACE=$ROOT/workspace"

run_linked_oc_from_workspace run .
assert_arg "WORKSPACE=$WORKSPACE"
assert_arg "ARG=$ROOT/docker-compose.yml"
assert_arg "ARG=$ROOT"

run_linked_oc_without_workspace
assert_arg "WORKSPACE=$WORKSPACE"

rm -f "$FAKE_LOG"
if FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" PATH="$FAKE_BIN:$PATH" "$ROOT/oc" run "$TEMP_DIR/missing"; then
    printf 'missing workspace was accepted\n' >&2
    exit 1
fi
if [[ -e "$FAKE_LOG" ]]; then
    printf 'docker was invoked for a missing workspace\n' >&2
    exit 1
fi

rm -f "$FAKE_LOG"
if FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" PATH="$FAKE_BIN:$PATH" \
    "$ROOT/oc" update --bad >/dev/null 2>&1; then
    printf 'unknown update flag was accepted\n' >&2
    exit 1
fi
if [[ -e "$FAKE_LOG" ]]; then
    printf 'docker was invoked for an unknown update flag\n' >&2
    exit 1
fi

# OC_DOCKER=0 (the default) must not start a Docker sidecar.
run_oc run "$WORKSPACE"
assert_call_count 1
assert_not_arg "ARG=--profile"
assert_not_arg "ARG=DOCKER_HOST=tcp://dind:2376"

# OC_DOCKER=1 starts the rootless sidecar and points the session at it.
run_oc_with_docker 1 run "$WORKSPACE"
assert_call_count 2
assert_call_arg 1 "ARG=--profile"
assert_call_arg 1 "ARG=docker"
assert_call_arg 1 "ARG=up"
assert_call_arg 1 "ARG=-d"
assert_call_arg 1 "ARG=--wait"
assert_call_arg 1 "ARG=dind"
assert_call_arg 2 "ARG=run"
assert_call_arg 2 "ARG=--rm"
assert_call_arg 2 "ARG=DOCKER_HOST=tcp://dind:2376"
assert_call_arg 2 "ARG=DOCKER_TLS_VERIFY=1"
assert_call_arg 2 "ARG=DOCKER_CERT_PATH=/dind-certs/client"
assert_call_arg 2 "ARG=oc-session"

# OC_DOCKER=rootless selects the same tier as 1.
run_oc_with_docker rootless run "$WORKSPACE"
assert_call_count 2
assert_call_arg 1 "ARG=dind"
assert_call_arg 2 "ARG=DOCKER_HOST=tcp://dind:2376"

# OC_DOCKER=privileged selects the privileged sidecar profile and service.
run_oc_with_docker privileged run "$WORKSPACE"
assert_call_count 2
assert_call_arg 1 "ARG=--profile"
assert_call_arg 1 "ARG=docker-privileged"
assert_call_arg 1 "ARG=dind-privileged"
assert_call_arg 2 "ARG=DOCKER_HOST=tcp://dind-privileged:2376"

# ./oc web receives the Docker environment too.
run_oc_with_docker 1 web "$WORKSPACE"
assert_call_count 2
assert_call_arg 2 "ARG=--service-ports"
assert_call_arg 2 "ARG=DOCKER_HOST=tcp://dind:2376"

# Non-tmux sessions receive the Docker environment too.
run_oc_with_docker 1 run --no-tmux "$WORKSPACE"
assert_call_count 2
assert_call_arg 2 "ARG=DOCKER_HOST=tcp://dind:2376"

# An invalid OC_DOCKER value fails before Docker is called.
rm -f "$FAKE_LOG"
if FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" OC_DOCKER=bogus PATH="$FAKE_BIN:$PATH" \
    "$ROOT/oc" run "$WORKSPACE" 2> "$TEMP_DIR/stderr"; then
    printf 'invalid OC_DOCKER value was accepted\n' >&2
    exit 1
fi
if [[ -e "$FAKE_LOG" ]]; then
    printf 'docker was invoked for an invalid OC_DOCKER value\n' >&2
    exit 1
fi
assert_stderr_contains "OC_DOCKER"

# A failed sidecar start stops the session before compose run.
rm -f "$FAKE_LOG"
if FAKE_DOCKER_LOG="$FAKE_LOG" FAKE_DOCKER_FAIL_ARG="--wait" WORKSPACE="$WORKSPACE" \
    OC_DOCKER=1 PATH="$FAKE_BIN:$PATH" "$ROOT/oc" run "$WORKSPACE" 2> "$TEMP_DIR/stderr"; then
    printf 'failed sidecar start was accepted\n' >&2
    exit 1
fi
assert_call_count 1
assert_call_arg 1 "ARG=dind"
assert_stderr_contains "failed to start"

# OC_DOCKER is read from the repository .env; the environment wins.
DOTENV_ROOT="$TEMP_DIR/dotenv"
mkdir -p "$DOTENV_ROOT"
cp "$ROOT/oc" "$DOTENV_ROOT/oc"
printf 'OC_DOCKER=privileged\n' > "$DOTENV_ROOT/.env"
: > "$FAKE_LOG"
env -u TMUX -u OC_DOCKER FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" \
    PATH="$FAKE_BIN:$PATH" "$DOTENV_ROOT/oc" run "$WORKSPACE"
assert_call_count 2
assert_call_arg 1 "ARG=docker-privileged"
assert_call_arg 2 "ARG=DOCKER_HOST=tcp://dind-privileged:2376"

: > "$FAKE_LOG"
FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" OC_DOCKER=0 env -u TMUX \
    PATH="$FAKE_BIN:$PATH" "$DOTENV_ROOT/oc" run "$WORKSPACE"
assert_call_count 1
assert_not_arg "ARG=--profile"

# --dind selects the rootless tier for one session.
run_oc run --dind "$WORKSPACE"
assert_call_count 2
assert_call_arg 1 "ARG=docker"
assert_call_arg 1 "ARG=dind"
assert_call_arg 2 "ARG=DOCKER_HOST=tcp://dind:2376"

# --dind=privileged selects the privileged tier.
run_oc run --dind=privileged "$WORKSPACE"
assert_call_count 2
assert_call_arg 1 "ARG=docker-privileged"
assert_call_arg 1 "ARG=dind-privileged"
assert_call_arg 2 "ARG=DOCKER_HOST=tcp://dind-privileged:2376"

# The --dind flag overrides OC_DOCKER.
run_oc_with_docker 0 run --dind "$WORKSPACE"
assert_call_count 2
assert_call_arg 1 "ARG=docker"
assert_call_arg 2 "ARG=DOCKER_HOST=tcp://dind:2376"

# The --dind flag overrides .env.
: > "$FAKE_LOG"
env -u TMUX -u OC_DOCKER FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" \
    PATH="$FAKE_BIN:$PATH" "$DOTENV_ROOT/oc" run --dind "$WORKSPACE"
assert_call_count 2
assert_call_arg 1 "ARG=docker"
assert_call_arg 2 "ARG=DOCKER_HOST=tcp://dind:2376"

# --dind works for web sessions.
run_oc web --dind "$WORKSPACE"
assert_call_count 2
assert_call_arg 2 "ARG=--service-ports"
assert_call_arg 2 "ARG=DOCKER_HOST=tcp://dind:2376"

# --dind works for view sessions.
VIEW_REPO="$TEMP_DIR/viewrepo"
mkdir -p "$VIEW_REPO/.ocviews/main/scratch"
: > "$VIEW_REPO/.ocviews/main/manifest.txt"
: > "$FAKE_LOG"
(
    cd "$VIEW_REPO"
    FAKE_DOCKER_LOG="$FAKE_LOG" OC_DOCKER=0 PATH="$FAKE_BIN:$PATH" \
        env -u TMUX "$ROOT/oc" view main --dind
)
assert_call_count 2
assert_call_arg 1 "ARG=docker"
assert_call_arg 2 "ARG=DOCKER_HOST=tcp://dind:2376"

# A --dind after the workspace reaches the agent, not the launcher.
run_oc run "$WORKSPACE" --dind
assert_call_count 1
assert_not_arg "ARG=--profile"
assert_arg "ARG=--dind"

# An invalid --dind value fails before Docker is called.
rm -f "$FAKE_LOG"
if FAKE_DOCKER_LOG="$FAKE_LOG" WORKSPACE="$WORKSPACE" OC_DOCKER=0 \
    PATH="$FAKE_BIN:$PATH" "$ROOT/oc" run --dind=bogus "$WORKSPACE" 2> "$TEMP_DIR/stderr"; then
    printf 'invalid --dind value was accepted\n' >&2
    exit 1
fi
if [[ -e "$FAKE_LOG" ]]; then
    printf 'docker was invoked for an invalid --dind value\n' >&2
    exit 1
fi
assert_stderr_contains "OC_DOCKER"

printf 'launcher tests passed\n'
