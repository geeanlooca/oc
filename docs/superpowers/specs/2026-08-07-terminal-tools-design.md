# Terminal Tools Design

## Goal

Extend the `oc-box` image with tmux, Vim, ripgrep, and fzf, using the checked-in
terminal configurations. OpenCode interactive sessions should run inside tmux
while retaining the existing disposable-container lifecycle.

## Image Configuration

The Dockerfile will install `tmux`, `vim`, `ripgrep`, and `fzf` from Debian's
package repositories alongside the existing system tools. It will copy:

- `tools/tmux/tmux.conf` to `/home/node/.config/tmux/tmux.conf`
- `tools/vim/.vimrc` to `/home/node/.vimrc`

The build will clone TPM into `/home/node/.tmux/plugins/tpm` and Vundle into
`/home/node/.vim/bundle/Vundle.vim`. It will then run Vundle's headless plugin
installation command and TPM's plugin installation command, with ownership
adjusted for the non-root `node` user. Plugin installation occurs at image build
time, so `./oc update` is required after changing the checked-in configs or
plugin declarations.

## Runtime Behavior

The `opencode` Compose service will invoke OpenCode through tmux, using a fixed
session name such as `opencode` and the existing terminal as the tmux client.
The `opencode-web` service remains unchanged and does not use tmux.

Because sessions continue to use `docker compose run --rm`, detaching from tmux
ends the foreground client and the disposable container is removed. The tmux
server and its session are not expected to survive that container lifecycle.

## Verification

Static tests will verify package installation, config destinations, plugin
manager setup/install commands, and tmux-based service/launcher behavior. The
existing shell checks, Compose rendering, and diff checks remain required.
