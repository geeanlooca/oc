# Run OpenCode Without tmux

## Goal

Let `./oc run` start OpenCode directly instead of inside the container's
`opencode` tmux session, so callers who already have a tmux session do not end
up with nested tmux clients.

## Interface

```
./oc run [--tmux|--no-tmux] [workspace] [opencode arguments...]
```

Flags must appear before the optional workspace positional, matching the
existing rule that the first positional argument is the workspace.

Precedence:

1. `--no-tmux` - always run OpenCode directly.
2. `--tmux` - always use the `opencode` tmux session.
3. Neither flag - auto-detect: when `$TMUX` is already set in the caller's
   environment, skip tmux; otherwise keep today's tmux behavior.

## Behavior

- tmux path (unchanged): the container command is `oc-session "$@"`, which runs
  `tmux new-session -A -s opencode opencode "$@"` and keeps a fallback shell
  after detach.
- no-tmux path: the container command is `opencode "$@"`. When OpenCode exits,
  the disposable container ends. No fallback shell is started because the
  caller already owns a shell/tmux session.

## Files

- `oc` - parse the flags in the `run` case, resolve `$TMUX`, and choose between
  `oc-session` and `opencode` as the container command.
- `tests/test_oc.sh` - assert `--no-tmux` passes `opencode` (not `oc-session`),
  `--tmux` passes `oc-session` even when `TMUX` is set, and auto-detect passes
  `opencode` when `TMUX` is set.
- `README.md` and the `oc` usage text - document the flags and auto-detection.

## Non-goals

- No changes to `web`, `version`, or `update`.
- No changes to `oc-session`, the tmux configuration, or the image.
