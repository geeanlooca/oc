#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TEMP_DIR="$(mktemp -d)"
FAKE_BIN="$TEMP_DIR/bin"
FAKE_LOG="$TEMP_DIR/docker.log"
REPO="$TEMP_DIR/repo"
VIEW_ROOT="$REPO/.ocviews"
mkdir -p "$FAKE_BIN"
trap 'rm -rf "$TEMP_DIR"' EXIT

# Fake docker compose: appends the compose arguments plus the view-related
# environment to $FAKE_DOCKER_LOG. When FAKE_PICK_LINES is set it acts as the
# picker and writes the selection file the real oc-pick produces inside the
# container, using the OC_VIEW_ROOT directory that oc exports.
cat > "$FAKE_BIN/docker" <<'FAKE_DOCKER'
#!/usr/bin/env bash
set -euo pipefail
{
    printf 'WORKSPACE=%s\n' "${WORKSPACE-}"
    printf 'OC_VIEW_REPO=%s\n' "${OC_VIEW_REPO-}"
    printf 'OC_VIEW_ROOT=%s\n' "${OC_VIEW_ROOT-}"
    printf 'ARG=%s\n' "$@"
} >> "$FAKE_DOCKER_LOG"
if [[ -n "${FAKE_PICK_LINES:-}" && -n "${OC_VIEW_ROOT:-}" ]]; then
    printf '%s\n' "$FAKE_PICK_LINES" | tr ';' '\n' | sort -u > "${OC_VIEW_ROOT:?}/.picked"
fi
FAKE_DOCKER
chmod +x "$FAKE_BIN/docker"

# Fixture repository with tracked, untracked, and ignored files.
setup_repo() {
    rm -rf "$REPO"
    mkdir -p "$REPO/src" "$REPO/docs" "$REPO/docs2" "$REPO/deep" "$REPO/deep2" \
        "$REPO/big/node_modules" "$REPO/otherignored"
    printf 'a\n' > "$REPO/src/a.c"
    printf 'b\n' > "$REPO/src/b.c"
    printf 'readme\n' > "$REPO/docs/readme.md"
    printf 'x\n' > "$REPO/docs2/x.c"
    printf 'y\n' > "$REPO/docs2/y.c"
    printf 'z\n' > "$REPO/deep/z.c"
    printf 'w\n' > "$REPO/deep2/w.c"
    printf 'node\n' > "$REPO/big/node_modules/x.js"
    printf 'one\n' > "$REPO/otherignored/one.txt"
    printf '.hidden\n' > "$REPO/.hiddenfile"
    (cd "$REPO" && git init -q && printf 'node_modules/\notherignored/\n' > .gitignore)
}

scratch_of() { printf '%s/%s/scratch' "$VIEW_ROOT" "$1"; }
manifest_of() { printf '%s/%s/manifest.txt' "$VIEW_ROOT" "$1"; }

fail() {
    printf 'test failed: %s\n' "$1" >&2
    cat "$FAKE_LOG" >&2
    exit 1
}

assert_log() {
    grep -Fxq "$1" "$FAKE_LOG" || fail "expected docker log line: $1"
}

assert_no_log() {
    if grep -Fxq "$1" "$FAKE_LOG"; then
        fail "unexpected docker log line: $1"
    fi
}

assert_same_inode() {
    [[ "$(stat -c '%d:%i' "$1")" == "$(stat -c '%d:%i' "$2")" ]] \
        || fail "not the same inode: $1 <-> $2"
}

assert_manifest() {
    local name="$1" expected="$2"
    diff -u <(printf '%b' "$expected") "$(manifest_of "$name")" \
        || fail "manifest of $name differs (expected: $expected)"
}

run_oc() {
    : > "$FAKE_LOG"
    (
        cd "$REPO"
        FAKE_DOCKER_LOG="$FAKE_LOG" PATH="$FAKE_BIN:$PATH" \
            env -u TMUX -u WORKSPACE -u OC_VIEW_REPO -u OC_VIEW_ROOT "$ROOT/oc" "$@"
    )
}

run_oc_fail() {
    : > "$FAKE_LOG"
    if (
        cd "$REPO"
        FAKE_DOCKER_LOG="$FAKE_LOG" PATH="$FAKE_BIN:$PATH" \
            env -u TMUX -u WORKSPACE -u OC_VIEW_REPO -u OC_VIEW_ROOT "$ROOT/oc" "$@"
    ) > /dev/null 2> "$TEMP_DIR/stderr"; then
        printf 'expected failure: oc %s\n' "$*" >&2
        exit 1
    fi
}

run_oc_out() {
    local stdout_file="$1"
    shift
    : > "$FAKE_LOG"
    (
        cd "$REPO"
        FAKE_DOCKER_LOG="$FAKE_LOG" PATH="$FAKE_BIN:$PATH" \
            env -u TMUX -u WORKSPACE -u OC_VIEW_REPO -u OC_VIEW_ROOT "$ROOT/oc" "$@"
    ) > "$stdout_file"
}

# ---------------------------------------------------------------------------
# 1. new: the fake picker selects the docs2/ directory; the host expands the
# directory with git-aware file enumeration (ignored files stay out), writes
# the manifest, hard links every file, and starts the session.
setup_repo
FAKE_PICK_LINES='docs2/' run_oc view new --name main
assert_log "ARG=run"
assert_log "ARG=--rm"
assert_log "ARG=opencode-pick"
assert_log "ARG=oc-pick"
assert_log "ARG=new"
assert_log "OC_VIEW_REPO=$REPO"
assert_log "OC_VIEW_ROOT=$VIEW_ROOT/main"
assert_log "ARG=oc-session"
assert_manifest main 'docs2/x.c\ndocs2/y.c\n'
if [[ -e "$VIEW_ROOT/main/.picked" ]]; then
    fail "picked file was not cleaned up"
fi
assert_same_inode "$(scratch_of main)/docs2/x.c" "$REPO/docs2/x.c"
assert_same_inode "$(scratch_of main)/docs2/y.c" "$REPO/docs2/y.c"
grep -qxF '**/.ocviews/' "$REPO/.git/info/exclude" \
    || fail "exclude pattern not registered"
if [[ -e "$(scratch_of main)/big" ]]; then
    fail "ignored directory was linked into the view"
fi
if grep -Fxq '.hiddenfile' "$(manifest_of main)"; then
    fail "an unrelated file landed in the manifest"
fi

# 2. add with explicit paths: appends to the manifest and hard links.
run_oc view add main -- src/a.c
assert_manifest main 'docs2/x.c\ndocs2/y.c\nsrc/a.c\n'
assert_same_inode "$(scratch_of main)/src/a.c" "$REPO/src/a.c"

# 3. add rejects a missing file and an escaping path without changing state.
run_oc_fail view add main -- missing.c
run_oc_fail view add main -- ../outside.c
assert_manifest main 'docs2/x.c\ndocs2/y.c\nsrc/a.c\n'

# 4. rm with an explicit path: unlinks the view copy, keeps the repo file.
run_oc view rm main -- docs2/x.c
assert_manifest main 'docs2/y.c\nsrc/a.c\n'
if [[ -e "$(scratch_of main)/docs2/x.c" ]]; then
    fail "removed file still linked in the view"
fi
[[ -f "$REPO/docs2/x.c" ]] || fail "repo file lost when deselected"

# 5. rm without paths: the picker lists the current selection and removes the
# picked entries.
FAKE_PICK_LINES='docs2/y.c' run_oc view rm main
assert_log "ARG=oc-pick"
assert_log "ARG=remove"
assert_manifest main 'src/a.c\n'

# 6. run: workspace env points at the scratch folder; the repo is not exported.
run_oc view add main -- src/b.c docs/readme.md
assert_manifest main 'docs/readme.md\nsrc/a.c\nsrc/b.c\n'
run_oc view run main
assert_log "WORKSPACE=$(scratch_of main)"
assert_log "ARG=opencode"
assert_log "ARG=oc-session"
assert_no_log "OC_VIEW_REPO=$REPO"

# 7. run rebuilds a missing view link automatically.
rm "$(scratch_of main)/src/b.c"
run_oc view run main
assert_same_inode "$(scratch_of main)/src/b.c" "$REPO/src/b.c"

# 8. check detects drift after a write-temp-rename save; repair copies the
# edits back and relinks.
printf 'drifted\n' > "$TEMP_DIR/drift-new"
mv "$TEMP_DIR/drift-new" "$(scratch_of main)/src/a.c"
run_oc_out "$TEMP_DIR/check.out" view check main
grep -Fq 'src/a.c' "$TEMP_DIR/check.out" || fail "drifted file not reported"
grep -Fq 'oc view check --repair main' "$TEMP_DIR/check.out" \
    || fail "repair hint missing"
run_oc view check --repair main
assert_same_inode "$(scratch_of main)/src/a.c" "$REPO/src/a.c"
[[ "$(cat "$REPO/src/a.c")" == "drifted" ]] || fail "repair lost the view edits"
run_oc_out "$TEMP_DIR/check2.out" view check main
if grep -Fq 'src/a.c' "$TEMP_DIR/check2.out"; then
    fail "drift still reported after repair"
fi

# 9. a repo file deleted outside the view: repair recreates it by relinking
# the copy that still exists in the view.
rm "$REPO/src/b.c"
run_oc view check --repair main
[[ -f "$REPO/src/b.c" ]] || fail "repair did not restore the deleted repo file"
assert_same_inode "$(scratch_of main)/src/b.c" "$REPO/src/b.c"

# 10. del removes the view directory; the repo files keep their links.
printf 'y\n' | run_oc view del main
if [[ -e "$VIEW_ROOT/main" ]]; then
    fail "view directory still present"
fi
[[ "$(cat "$REPO/docs/readme.md")" == "readme" ]] || fail "repo file lost on del"
run_oc_fail view del main

# 11. ls lists views; a second view runs through the interactive menu path.
FAKE_PICK_LINES='docs2/x.c' run_oc view new --name second > /dev/null
run_oc view ls > "$TEMP_DIR/ls.out"
grep -Fxq 'second' "$TEMP_DIR/ls.out" || fail "ls did not list existing views"
[[ "$(grep -cxF '**/.ocviews/' "$REPO/.git/info/exclude")" == "1" ]] \
    || fail "exclude pattern registered more than once"
run_oc view
assert_log "ARG=oc-session"
assert_log "WORKSPACE=$VIEW_ROOT/second/scratch"

# 12. invalid names, missing names, and unknown subcommands fail.
run_oc_fail view new --name ../escape
run_oc_fail view new --name 'bad name with spaces'
run_oc_fail view add '!invalid'
run_oc_fail view add
run_oc_fail view rm -- nosuch.c
run_oc_fail view bogus
grep -Fq 'Usage' "$TEMP_DIR/stderr" || fail "usage text missing on bad command"

# 13. scratch-only files: --from-scratch adopts files created by the agent in
# the view; deselecting never deletes them; a failed link creation rolls back
# the links created in that update and leaves the manifest untouched.
FAKE_PICK_LINES='docs2/x.c' run_oc view new --name scratchy > /dev/null
printf 'agent note\n' > "$(scratch_of scratchy)/agent_note.c"
run_oc view add scratchy --from-scratch
assert_manifest scratchy 'agent_note.c\ndocs2/x.c\n'
if [[ -f "$REPO/agent_note.c" ]]; then
    fail "scratch-only file must not be hard linked or copied to the repo"
fi
run_oc view rm scratchy -- agent_note.c
if [[ ! -f "$(scratch_of scratchy)/agent_note.c" ]]; then
    fail "deselected scratch-only file was lost"
fi
touch "$(scratch_of scratchy)/deep2"
run_oc_fail view add scratchy -- deep/z.c deep2/w.c
assert_manifest scratchy 'docs2/x.c\n'
if [[ -f "$(scratch_of scratchy)/deep/z.c" ]]; then
    fail "rollback left a newly created link"
fi

printf 'view tests passed\n'
