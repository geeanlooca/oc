#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT

MARKER="# Added by dockerized coding agents bootstrap."

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

make_bin() {
    local dir="$1"
    local tool
    mkdir -p "$dir"
    for tool in bash cat dirname grep ln mkdir readlink rm touch; do
        ln -s "$(command -v "$tool")" "$dir/$tool"
    done
}

add_fake_tmux() {
    local dir="$1"
    cat > "$dir/tmux" <<'FAKE_TMUX'
#!/usr/bin/env bash
printf 'tmux 3.5a\n'
FAKE_TMUX
    chmod +x "$dir/tmux"
}

run_bootstrap() {
    local home="$1"
    local shell="$2"
    local path="$3"
    shift 3
    HOME="$home" SHELL="$shell" PATH="$path" bash "$ROOT/bootstrap" "$@"
}

assert_link() {
    local link="$1"
    local target="$2"
    if [[ ! -L "$link" ]]; then
        fail "missing symlink: $link"
    fi
    if [[ "$(readlink "$link")" != "$target" ]]; then
        fail "wrong target for $link: $(readlink "$link")"
    fi
}

assert_contains() {
    local file="$1"
    local expected="$2"
    if ! grep -Fq -- "$expected" "$file"; then
        fail "missing text in $file: $expected"
    fi
}

assert_count() {
    local file="$1"
    local expected="$2"
    local text="$3"
    local actual
    actual="$(grep -Fc -- "$text" "$file" || true)"
    if [[ "$actual" != "$expected" ]]; then
        fail "expected $expected occurrences of '$text' in $file, found $actual"
    fi
}

assert_missing() {
    local path="$1"
    if [[ -e "$path" || -L "$path" ]]; then
        fail "unexpected path exists: $path"
    fi
}

assert_lacks() {
    local file="$1"
    local unexpected="$2"
    if grep -Fq -- "$unexpected" "$file"; then
        fail "unexpected text in $file: $unexpected"
    fi
}

BIN_NO_TMUX="$TEMP_DIR/bin-no-tmux"
make_bin "$BIN_NO_TMUX"

BIN_WITH_TMUX="$TEMP_DIR/bin-with-tmux"
make_bin "$BIN_WITH_TMUX"
add_fake_tmux "$BIN_WITH_TMUX"

HOME_LINKS="$TEMP_DIR/home-links"
mkdir -p "$HOME_LINKS"

run_bootstrap "$HOME_LINKS" /bin/bash "$BIN_NO_TMUX" > "$TEMP_DIR/links.out"
assert_link "$HOME_LINKS/.local/bin/oc" "$ROOT/oc"
assert_link "$HOME_LINKS/.local/bin/pi" "$ROOT/pi"
assert_contains "$HOME_LINKS/.bashrc" "$MARKER"
assert_contains "$HOME_LINKS/.bashrc" '.local/bin'
assert_missing "$HOME_LINKS/.tmux.conf"

run_bootstrap "$HOME_LINKS" /bin/bash "$BIN_NO_TMUX" > "$TEMP_DIR/links-rerun.out"
assert_link "$HOME_LINKS/.local/bin/oc" "$ROOT/oc"
assert_link "$HOME_LINKS/.local/bin/pi" "$ROOT/pi"
assert_count "$HOME_LINKS/.bashrc" 1 "$MARKER"
assert_missing "$HOME_LINKS/.tmux.conf"

HOME_ON_PATH="$TEMP_DIR/home-on-path"
mkdir -p "$HOME_ON_PATH/.local/bin"
run_bootstrap "$HOME_ON_PATH" /bin/bash "$HOME_ON_PATH/.local/bin:$BIN_NO_TMUX" > "$TEMP_DIR/on-path.out"
assert_link "$HOME_ON_PATH/.local/bin/oc" "$ROOT/oc"
assert_missing "$HOME_ON_PATH/.bashrc"

HOME_ZSH="$TEMP_DIR/home-zsh"
mkdir -p "$HOME_ZSH"
run_bootstrap "$HOME_ZSH" /usr/bin/zsh "$BIN_NO_TMUX" > "$TEMP_DIR/zsh.out"
assert_contains "$HOME_ZSH/.zshrc" "$MARKER"
assert_missing "$HOME_ZSH/.bashrc"

HOME_PROFILE="$TEMP_DIR/home-profile"
mkdir -p "$HOME_PROFILE"
run_bootstrap "$HOME_PROFILE" /bin/sh "$BIN_NO_TMUX" > "$TEMP_DIR/profile.out"
assert_contains "$HOME_PROFILE/.profile" "$MARKER"
assert_missing "$HOME_PROFILE/.bashrc"
assert_missing "$HOME_PROFILE/.zshrc"

HOME_CONFLICT="$TEMP_DIR/home-conflict"
mkdir -p "$HOME_CONFLICT/.local/bin"
printf 'keep me\n' > "$HOME_CONFLICT/.local/bin/oc"
printf 'n\n' | HOME="$HOME_CONFLICT" SHELL=/bin/bash PATH="$BIN_NO_TMUX" \
    bash "$ROOT/bootstrap" > "$TEMP_DIR/conflict-decline.out" 2>&1
if [[ "$(cat "$HOME_CONFLICT/.local/bin/oc")" != "keep me" ]]; then
    fail "declined file was changed"
fi
assert_contains "$TEMP_DIR/conflict-decline.out" "Kept existing file"
assert_link "$HOME_CONFLICT/.local/bin/pi" "$ROOT/pi"

HOME_CONFLICT_ACCEPT="$TEMP_DIR/home-conflict-accept"
mkdir -p "$HOME_CONFLICT_ACCEPT/.local/bin"
printf 'keep me\n' > "$HOME_CONFLICT_ACCEPT/.local/bin/oc"
printf 'y\n' | HOME="$HOME_CONFLICT_ACCEPT" SHELL=/bin/bash PATH="$BIN_NO_TMUX" \
    bash "$ROOT/bootstrap" > "$TEMP_DIR/conflict-accept.out" 2>&1
assert_link "$HOME_CONFLICT_ACCEPT/.local/bin/oc" "$ROOT/oc"
assert_contains "$TEMP_DIR/conflict-accept.out" "Replaced"

HOME_CONFLICT_EOF="$TEMP_DIR/home-conflict-eof"
mkdir -p "$HOME_CONFLICT_EOF/.local/bin"
printf 'keep me\n' > "$HOME_CONFLICT_EOF/.local/bin/oc"
HOME="$HOME_CONFLICT_EOF" SHELL=/bin/bash PATH="$BIN_NO_TMUX" \
    bash "$ROOT/bootstrap" < /dev/null > "$TEMP_DIR/conflict-eof.out" 2>&1
if [[ "$(cat "$HOME_CONFLICT_EOF/.local/bin/oc")" != "keep me" ]]; then
    fail "file was changed without confirmation"
fi

HOME_FORCE="$TEMP_DIR/home-force"
mkdir -p "$HOME_FORCE/.local/bin"
printf 'keep me\n' > "$HOME_FORCE/.local/bin/oc"
run_bootstrap "$HOME_FORCE" /bin/bash "$BIN_NO_TMUX" --force > "$TEMP_DIR/force.out"
assert_link "$HOME_FORCE/.local/bin/oc" "$ROOT/oc"
assert_link "$HOME_FORCE/.local/bin/pi" "$ROOT/pi"
assert_contains "$TEMP_DIR/force.out" "Replaced"
assert_lacks "$TEMP_DIR/force.out" "Replace existing"

HOME_LINK_CONFLICT="$TEMP_DIR/home-link-conflict"
mkdir -p "$HOME_LINK_CONFLICT/.local/bin"
ln -s "$TEMP_DIR/elsewhere" "$HOME_LINK_CONFLICT/.local/bin/oc"
printf 'n\n' | HOME="$HOME_LINK_CONFLICT" SHELL=/bin/bash PATH="$BIN_NO_TMUX" \
    bash "$ROOT/bootstrap" > "$TEMP_DIR/link-conflict-decline.out" 2>&1
if [[ "$(readlink "$HOME_LINK_CONFLICT/.local/bin/oc")" != "$TEMP_DIR/elsewhere" ]]; then
    fail "declined symlink was changed"
fi
assert_contains "$TEMP_DIR/link-conflict-decline.out" "Kept existing link"

run_bootstrap "$HOME_LINK_CONFLICT" /bin/bash "$BIN_NO_TMUX" --force > "$TEMP_DIR/link-conflict-force.out"
assert_link "$HOME_LINK_CONFLICT/.local/bin/oc" "$ROOT/oc"
assert_lacks "$TEMP_DIR/link-conflict-force.out" "Replace existing link"

HOME_DIRECTORY_CONFLICT="$TEMP_DIR/home-directory-conflict"
mkdir -p "$HOME_DIRECTORY_CONFLICT/.local/bin/oc"
if run_bootstrap "$HOME_DIRECTORY_CONFLICT" /bin/bash "$BIN_NO_TMUX" --force > "$TEMP_DIR/directory-conflict.out" 2>&1; then
    fail "directory was replaced"
fi
if [[ ! -d "$HOME_DIRECTORY_CONFLICT/.local/bin/oc" ]]; then
    fail "directory was removed"
fi

HOME_TMUX="$TEMP_DIR/home-tmux"
mkdir -p "$HOME_TMUX"
run_bootstrap "$HOME_TMUX" /bin/bash "$BIN_WITH_TMUX" > "$TEMP_DIR/tmux.out"
assert_contains "$HOME_TMUX/.tmux.conf" "set -g extended-keys on"
assert_contains "$HOME_TMUX/.tmux.conf" "set -as terminal-features ',*:extkeys'"
assert_contains "$HOME_TMUX/.tmux.conf" "set -s set-clipboard on"
assert_contains "$HOME_TMUX/.tmux.conf" "set -as terminal-features ',xterm*:clipboard'"
assert_contains "$HOME_TMUX/.tmux.conf" "set -g allow-passthrough on"

run_bootstrap "$HOME_TMUX" /bin/bash "$BIN_WITH_TMUX" > "$TEMP_DIR/tmux-rerun.out"
assert_count "$HOME_TMUX/.tmux.conf" 1 "$MARKER"
assert_count "$HOME_TMUX/.tmux.conf" 1 "set -g extended-keys on"
assert_count "$HOME_TMUX/.tmux.conf" 1 "set -s set-clipboard on"
assert_count "$HOME_TMUX/.tmux.conf" 1 "set -g allow-passthrough on"

HOME_TMUX_EXISTING="$TEMP_DIR/home-tmux-existing"
mkdir -p "$HOME_TMUX_EXISTING"
printf 'set -g mouse on\nset -g extended-keys on\n' > "$HOME_TMUX_EXISTING/.tmux.conf"
run_bootstrap "$HOME_TMUX_EXISTING" /bin/bash "$BIN_WITH_TMUX" > "$TEMP_DIR/tmux-existing.out"
assert_contains "$HOME_TMUX_EXISTING/.tmux.conf" "set -g mouse on"
assert_count "$HOME_TMUX_EXISTING/.tmux.conf" 1 "set -g extended-keys on"
assert_count "$HOME_TMUX_EXISTING/.tmux.conf" 1 "$MARKER"
assert_contains "$HOME_TMUX_EXISTING/.tmux.conf" "set -s set-clipboard on"

HOME_TMUX_XDG="$TEMP_DIR/home-tmux-xdg"
mkdir -p "$HOME_TMUX_XDG/.config/tmux"
printf 'set -g mouse on\n' > "$HOME_TMUX_XDG/.config/tmux/tmux.conf"
run_bootstrap "$HOME_TMUX_XDG" /bin/bash "$BIN_WITH_TMUX" > "$TEMP_DIR/tmux-xdg.out"
assert_contains "$HOME_TMUX_XDG/.config/tmux/tmux.conf" "set -g mouse on"
assert_contains "$HOME_TMUX_XDG/.config/tmux/tmux.conf" "$MARKER"
assert_contains "$HOME_TMUX_XDG/.config/tmux/tmux.conf" "set -s set-clipboard on"
assert_missing "$HOME_TMUX_XDG/.tmux.conf"

HOME_USAGE="$TEMP_DIR/home-usage"
mkdir -p "$HOME_USAGE"
HOME="$HOME_USAGE" SHELL=/bin/bash PATH="$BIN_NO_TMUX" \
    bash "$ROOT/bootstrap" --help > "$TEMP_DIR/help.out"
assert_contains "$TEMP_DIR/help.out" "Usage:"
assert_contains "$TEMP_DIR/help.out" "--force"
assert_missing "$HOME_USAGE/.local/bin/oc"

if HOME="$HOME_USAGE" SHELL=/bin/bash PATH="$BIN_NO_TMUX" \
    bash "$ROOT/bootstrap" --unknown > "$TEMP_DIR/unknown.out" 2>&1; then
    fail "unknown argument was accepted"
fi
assert_contains "$TEMP_DIR/unknown.out" "Usage:"

HOME_SYMLINK="$TEMP_DIR/home-symlink"
mkdir -p "$HOME_SYMLINK"
BOOTSTRAP_LINK="$TEMP_DIR/bootstrap"
ln -s "$ROOT/bootstrap" "$BOOTSTRAP_LINK"
HOME="$HOME_SYMLINK" SHELL=/bin/bash PATH="$BIN_NO_TMUX" "$BOOTSTRAP_LINK" > "$TEMP_DIR/symlink.out"
assert_link "$HOME_SYMLINK/.local/bin/oc" "$ROOT/oc"
assert_link "$HOME_SYMLINK/.local/bin/pi" "$ROOT/pi"

printf 'bootstrap tests passed\n'
