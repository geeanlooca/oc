#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TEMP_DIR="$(mktemp -d)"
BIN="$TEMP_DIR/bin"
LOG="$TEMP_DIR/log"
ERR="$TEMP_DIR/err"
mkdir -p "$BIN"
trap 'rm -rf "$TEMP_DIR"' EXIT

cat > "$BIN/git" <<'FAKE_GIT'
#!/usr/bin/env bash
printf 'git:%s\n' "$*" >> "$GIT_TEST_LOG"
FAKE_GIT

cat > "$BIN/docker-entrypoint.sh" <<'FAKE_ENTRYPOINT'
#!/usr/bin/env bash
printf 'entrypoint:%s\n' "$*" >> "$GIT_TEST_LOG"
exec "$@"
FAKE_ENTRYPOINT

cat > "$BIN/run-command" <<'FAKE_COMMAND'
#!/usr/bin/env bash
printf 'command:%s\n' "$*" >> "$GIT_TEST_LOG"
FAKE_COMMAND
chmod +x "$BIN/git" "$BIN/docker-entrypoint.sh" "$BIN/run-command"

run_identity() {
    : > "$LOG"
    : > "$ERR"
    env -u GIT_USER_NAME -u GIT_USER_EMAIL \
        GIT_TEST_LOG="$LOG" PATH="$BIN:$PATH" \
        "$@" "$ROOT/tools/git/git-identity" run-command 2> "$ERR"
}

fail() {
    printf '%s\n' "$1" >&2
    cat "$LOG" >&2
    exit 1
}

# Both values set: configure name and email, then run the command.
run_identity GIT_USER_NAME="Test User" GIT_USER_EMAIL="test@example.com"
grep -Fxq 'git:config --global --replace-all user.name Test User' "$LOG" \
    || fail 'user.name was not configured'
grep -Fxq 'git:config --global --replace-all user.email test@example.com' "$LOG" \
    || fail 'user.email was not configured'
grep -Fxq 'entrypoint:run-command' "$LOG" \
    || fail 'base entrypoint was not called'
grep -Fxq 'command:' "$LOG" \
    || fail 'requested command did not run'

# One value missing: warn, do not configure, and still run the command.
run_identity GIT_USER_NAME="Test User"
if grep -q '^git:' "$LOG"; then
    fail 'git was called with an incomplete identity'
fi
grep -Fq 'set both GIT_USER_NAME and GIT_USER_EMAIL' "$ERR" \
    || fail 'missing warning for an incomplete identity'
grep -Fxq 'command:' "$LOG" \
    || fail 'requested command did not run with an incomplete identity'

# No values set: leave git alone and run the command.
run_identity
if grep -q '^git:' "$LOG"; then
    fail 'git was called without an identity'
fi
grep -Fxq 'command:' "$LOG" \
    || fail 'requested command did not run without an identity'

printf 'git identity checks passed\n'
