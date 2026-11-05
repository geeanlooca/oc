#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TEMP_DIR="$(mktemp -d)"
FAKE_BIN="$TEMP_DIR/bin"
REPO="$TEMP_DIR/repo"
VIEW="$REPO/.ocviews/main"
FAKE_LOG="$TEMP_DIR/fzf.log"
mkdir -p "$FAKE_BIN"
trap 'rm -rf "$TEMP_DIR"' EXIT

# fzf stub that records every invocation on one log line and never waits.
# FAKE_UNSUPPORTED_FLAGS names fzf options the stub pretends not to know
# (probe calls exit 2, like an old fzf). The selection phase exits with
# FAKE_FZF_RC and prints FAKE_FZF_OUT.
cat > "$FAKE_BIN/fzf" <<'FAKE_FZF'
#!/usr/bin/env bash
set -euo pipefail
input_file="$(mktemp)"
cat > "$input_file"
{
    printf 'CALL'
    printf ' %q' "$@"
    printf ' |IN|'
    tr '\0' '@' < "$input_file" | tr '\n' '|'
    printf '|\n'
} >> "$FAKE_LOG"
args=" $* "
for name in ${FAKE_UNSUPPORTED_FLAGS:-}; do
    if [[ "$args" == *" $name"* ]]; then
        rm -f "$input_file"
        printf 'unknown option: %s\n' "$name" >&2
        exit 2
    fi
done
if [[ "$*" == *--filter* ]]; then
    rm -f "$input_file"
    exit 1 # probe query matches nothing: supported
fi
printf '%b' "${FAKE_FZF_OUT:-docs2/x.c\ndocs2/y.c\n}"
rm -f "$input_file"
exit "${FAKE_FZF_RC:-0}"
FAKE_FZF
chmod +x "$FAKE_BIN/fzf"

fail() {
    printf 'test failed: %s\n' "$1" >&2
    cat "$FAKE_LOG" 2>/dev/null >&2
    exit 1
}

# The selection-phase invocation: last logged call without --filter.
selection_args() {
    grep '^CALL' "$FAKE_LOG" | grep -v -- '--filter' | tail -1
}

assert() {
    if ! eval "$2"; then
        printf 'assertion failed: %s (%s)\n' "$1" "$2" >&2
        exit 1
    fi
}

setup_repo() {
    rm -rf "$REPO"
    mkdir -p "$REPO/docs2" "$REPO/otherignored" "$VIEW/scratch"
    printf 'x\n' > "$REPO/docs2/x.c"
    printf 'y\n' > "$REPO/docs2/y.c"
    printf 's\n' > "$REPO/docs2/have space.c"
    printf 'ignored\n' > "$REPO/otherignored/one.txt"
    (cd "$REPO" && git init -q && printf 'otherignored/\n' > .gitignore)
}

run_pick() {
    setup_repo
    : > "$FAKE_LOG"
    (
        cd "$REPO"
        OC_PICK_REPO="$REPO" OC_PICK_VIEW="$VIEW" PATH="$FAKE_BIN:$PATH" \
            FAKE_LOG="$FAKE_LOG" \
            FAKE_UNSUPPORTED_FLAGS="${FAKE_UNSUPPORTED_FLAGS:-}" \
            FAKE_FZF_OUT="${FAKE_FZF_OUT:-}" FAKE_FZF_RC="${FAKE_FZF_RC:-0}" \
            "$ROOT/tools/view/oc-pick" "$1"
    ); return 0
}

no_leftovers() {
    local f
    for f in "$VIEW/.listing.tmp" "$VIEW/.listing.raw.tmp" \
        "$VIEW/.listing.combined.tmp" "$VIEW/.picked.tmp" "$VIEW/.picked.fzf0"; do
        if [[ -e "$f" ]]; then
            fail "leftover temp file: $f"
        fi
    done
}

# 1. Modern fzf: the selection is written sorted and deduplicated, a file
# name with a space survives the NUL transport, and temp files are cleaned
# up afterwards.
FAKE_FZF_OUT='docs2/y.c\ndocs2/x.c\ndocs2/have space.c\ndocs2/x.c\n' run_pick new
diff -u <(printf 'docs2/have space.c\ndocs2/x.c\ndocs2/y.c\n') "$VIEW/.picked" \
    || fail "picked content differs"
no_leftovers

# 2. A candidate listing contains every file (spaces intact) plus the folder
# of each file, so folders can be marked next to single files. Ignored files
# stay out.
listing_input="$(selection_args | sed 's/.*|IN|//; s/|$//')"
if [[ "$listing_input" != *"docs2/have space.c"* ]]; then
    fail "space in file name lost in the candidate listing"
fi
if [[ "$listing_input" != *"docs2@"* ]]; then
    fail "directory candidate missing from the listing"
fi
if [[ "$listing_input" == *'otherignored'* ]]; then
    fail "ignored file offered as a candidate"
fi

# 3. An old fzf: --title and preview flags are rejected in the probes; the
# selection phase must still run and succeed without them.
FAKE_UNSUPPORTED_FLAGS='--title --preview --toggle-preview' \
    FAKE_FZF_OUT='docs2/x.c\n' run_pick new
[[ -s "$VIEW/.picked" ]] || fail "pick failed on a fzf without fancy options"
if [[ "$(selection_args)" == *--title* ]]; then
    fail "unsupported --title still reached the selection phase"
fi
no_leftovers

# 4. Esc cancel: exit 130, no picked file, no leftovers.
FAKE_FZF_RC='130' run_pick new > "$TEMP_DIR/stdout" 2> "$TEMP_DIR/stderr" || {
    [[ "$?" == 130 ]] || fail "cancel did not exit 130"
}
if [[ -e "$VIEW/.picked" ]]; then
    fail "cancel wrote a picked file"
fi
no_leftovers

# 5. remove mode with an empty selection: quiet zero exit.
printf '' > "$VIEW/manifest.txt"
run_pick remove
if [[ -s "$FAKE_LOG" ]]; then
    fail "picker opened despite an empty selection"
fi
if [[ -e "$VIEW/.picked" ]]; then
    fail "remove wrote .picked without a selection"
fi

# 6. add mode hides entries that are already in the manifest.
printf 'docs2/x.c\n' > "$VIEW/manifest.txt"
FAKE_FZF_OUT='docs2/y.c\n' run_pick add
if grep '^CALL' "$FAKE_LOG" | grep -v -- '--filter' | tail -1 | grep -q 'x\.c |'
then
    fail "already-selected file offered in add mode"
fi
diff -u <(printf 'docs2/y.c\n') "$VIEW/.picked" || fail "add picked the wrong file"

printf 'oc-pick tests passed\n'
