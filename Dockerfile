# syntax=docker/dockerfile:1

# oc-box/Dockerfile
# Extends the Node image with the coding agents pre-installed and the company
# CA trusted.
# Build:        docker compose build
# Fast update:  ./oc update
# Full rebuild: ./oc update --full

FROM node:lts-trixie

ARG FZF_VERSION=0.74.3
ARG LAZYGIT_VERSION=0.66.2
ARG UV_VERSION=latest

# Install system and CLI tools. BuildKit cache mounts keep downloaded packages
# out of the image and reusable when this layer must rebuild.
#   ca-certificates - needed for update-ca-certificates
#   docker-*        - Docker client, buildx, and compose CLI plugins for
#                     sessions; the daemon is an optional sidecar
#   git             - agent file watching and context
#   tmux/vim        - terminal session and editor support
#   ripgrep         - fast search for the editor
#   fd-find         - fast file discovery (binary is fdfind; a symlink adds fd)
#   tree            - directory listing as a tree
#   htop/procps/less - process tools and paging
#   openssh-client  - SSH Git remotes
#   lazygit         - terminal Git interface
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        docker-buildx \
        docker-cli \
        docker-compose \
        fd-find \
        git \
        htop \
        jq \
        less \
        openssh-client \
        pipx \
        procps \
        python3 \
        python3-pip \
        ripgrep \
        tmux \
        tree \
        vim \
        wget \
    && ln -sf /usr/bin/fdfind /usr/local/bin/fd \
    && arch="$(dpkg --print-architecture)" \
    && case "$arch" in \
        amd64) fzf_arch="amd64"; lazygit_arch="x86_64" ;; \
        arm64) fzf_arch="arm64"; lazygit_arch="arm64" ;; \
        *) echo "Unsupported architecture: $arch" >&2; exit 1 ;; \
       esac \
    && wget -qO /tmp/fzf.tar.gz "https://github.com/junegunn/fzf/releases/download/v${FZF_VERSION}/fzf-${FZF_VERSION}-linux_${fzf_arch}.tar.gz" \
    && tar -xzf /tmp/fzf.tar.gz -C /usr/local/bin fzf \
    && rm /tmp/fzf.tar.gz \
    && wget -qO /tmp/lazygit.tar.gz "https://github.com/jesseduffield/lazygit/releases/download/v${LAZYGIT_VERSION}/lazygit_${LAZYGIT_VERSION}_linux_${lazygit_arch}.tar.gz" \
    && tar -xzf /tmp/lazygit.tar.gz -C /usr/local/bin lazygit \
    && rm /tmp/lazygit.tar.gz \
    && if [ -z "$UV_VERSION" ] || [ "$UV_VERSION" = "latest" ]; then uv_spec=uv; else uv_spec="uv==$UV_VERSION"; fi \
    && PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin pipx install "$uv_spec" \
    && mkdir -p /opt/venv \
    && chown -R node:node /opt/venv \
    && mkdir -p /home/node/.config/opencode /home/node/.local/state /home/node/.local/share/opencode /home/node/.cache/opencode /home/node/.cache/uv \
    && mkdir -p /home/node/.pi \
    && chown -R node:node /home/node/.config /home/node/.local /home/node/.cache /home/node/.pi

# Tell uv to create/use the venv at /opt/venv instead of .venv in the project dir
ENV UV_PROJECT_ENVIRONMENT=/opt/venv

# Ensure uv and the venv itself are on PATH for the non-root runtime user.
ENV PATH="/usr/local/bin:/opt/venv/bin:$PATH"

# pipx installs uv outside /root so the non-root runtime user can execute it.
RUN runuser -u node -- env HOME=/home/node uv --version

# tmux renders non-ASCII glyphs (logo, icons) as "_" without a UTF-8 locale.
# C.UTF-8 is built into Debian glibc; no locales package needed.
ENV LANG=C.UTF-8

# Trust optional custom CA certificates. Put .crt files in certs/.
# An empty directory is valid; update-ca-certificates then adds nothing.
COPY certs/ /usr/local/share/ca-certificates/
RUN update-ca-certificates

# Install the terminal configuration and plugin managers for the runtime user.
# Keep this layer before the agents so a fast agent update does not rerun the
# plugin installs.
RUN mkdir -p /home/node/.config/tmux /home/node/.tmux/plugins /home/node/.vim/bundle \
    && git clone --depth 1 https://github.com/tmux-plugins/tpm.git /home/node/.tmux/plugins/tpm \
    && git clone --depth 1 https://github.com/VundleVim/Vundle.vim.git /home/node/.vim/bundle/Vundle.vim
COPY tools/tmux/tmux.conf /home/node/.config/tmux/tmux.conf
COPY tools/vim/.vimrc /home/node/.vimrc
RUN chown -R node:node /home/node/.config/tmux /home/node/.tmux /home/node/.vim /home/node/.vimrc \
    && runuser -u node -- env HOME=/home/node vim -Nu /home/node/.vimrc -n -es \
    -c 'PluginInstall!' -c 'qa!' \
    && runuser -u node -- env HOME=/home/node /home/node/.tmux/plugins/tpm/bin/install_plugins \
    && chown -R node:node /home/node/.config/tmux /home/node/.tmux /home/node/.vim /home/node/.vimrc

# Install the coding agents in one layer. AGENT_REFRESH changes for every fast
# update so @latest resolves again. The npm cache mount keeps packages out of
# the image and speeds rebuilds. Keep this layer near the end so a fast update
# does not rebuild the terminal configuration.
ARG OPENCODE_VERSION=latest
ARG PI_VERSION=latest
ARG AGENT_REFRESH=0
RUN --mount=type=cache,target=/root/.npm,sharing=locked \
    echo "agent refresh: ${AGENT_REFRESH}" \
    && npm install -g "@opencode/cli@${OPENCODE_VERSION}" \
    && npm install -g --ignore-scripts "@earendil-works/pi-coding-agent@${PI_VERSION}" \
    && npm install -g "@fission-ai/openspec@latest"

# Session helpers and the Git identity entrypoint. These change rarely, so keep
# them after the agents. A script change does not rebuild the agents.
COPY tools/tmux/oc-session /usr/local/bin/oc-session
COPY tools/tmux/pi-session /usr/local/bin/pi-session
COPY tools/git/git-identity /usr/local/bin/git-identity
COPY tools/view/oc-pick /usr/local/bin/oc-pick
RUN chmod 0755 /usr/local/bin/oc-session /usr/local/bin/pi-session /usr/local/bin/git-identity /usr/local/bin/oc-pick

LABEL org.opencontainers.image.title="oc-box" \
      org.opencontainers.image.version="${OPENCODE_VERSION}"

# Configure the global Git identity from the environment before running the
# requested command. The script delegates to the base image entrypoint.
ENTRYPOINT ["/usr/local/bin/git-identity"]

WORKDIR /workspace
ENV HOME=/home/node
USER node
