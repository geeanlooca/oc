# oc-box/Dockerfile
# Extends the Node image with opencode pre-installed and the company CA trusted.
# Build:   docker compose build
# Rebuild with a newer opencode:  docker compose build --no-cache

FROM node:lts-trixie

ARG FZF_VERSION=0.74.3
ARG UV_VERSION=latest

# Install system deps:
#   ca-certificates - needed for update-ca-certificates
#   git             - opencode uses it for file watching and context
#   tmux/vim        - terminal session and editor support
#   ripgrep         - fast search for the editor
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        git \
        python3 \
        python3-pip \
        pipx \
    ripgrep \
        tmux \
        vim \
        wget \
    && rm -rf /var/lib/apt/lists/* \
    && arch="$(dpkg --print-architecture)" \
    && case "$arch" in \
        amd64) fzf_arch="amd64" ;; \
        arm64) fzf_arch="arm64" ;; \
        *) echo "Unsupported fzf architecture: $arch" >&2; exit 1 ;; \
       esac \
    && wget -qO /tmp/fzf.tar.gz "https://github.com/junegunn/fzf/releases/download/v${FZF_VERSION}/fzf-${FZF_VERSION}-linux_${fzf_arch}.tar.gz" \
    && tar -xzf /tmp/fzf.tar.gz -C /usr/local/bin fzf \
    && rm /tmp/fzf.tar.gz \
    && if [ -z "$UV_VERSION" ] || [ "$UV_VERSION" = "latest" ]; then uv_spec=uv; else uv_spec="uv==$UV_VERSION"; fi \
    && PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin pipx install "$uv_spec" \
    && mkdir -p /opt/venv \
    && chown -R node:node /opt/venv \
    && mkdir -p /home/node/.config/opencode /home/node/.local/state /home/node/.local/share/opencode /home/node/.cache/opencode \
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

# Trust the company CA at build time so every subsequent RUN also trusts it.
# The COPY requires this file; the build fails if it is absent.
COPY exampleCA.crt /usr/local/share/ca-certificates/company.crt
RUN update-ca-certificates

# Install the terminal configuration and plugin managers for the runtime user.
RUN mkdir -p /home/node/.config/tmux /home/node/.tmux/plugins /home/node/.vim/bundle \
    && git clone --depth 1 https://github.com/tmux-plugins/tpm.git /home/node/.tmux/plugins/tpm \
    && git clone --depth 1 https://github.com/VundleVim/Vundle.vim.git /home/node/.vim/bundle/Vundle.vim
COPY tools/tmux/tmux.conf /home/node/.config/tmux/tmux.conf
COPY tools/tmux/oc-session /usr/local/bin/oc-session
RUN chmod 0755 /usr/local/bin/oc-session
COPY tools/tmux/pi-session /usr/local/bin/pi-session
RUN chmod 0755 /usr/local/bin/pi-session
COPY tools/git/git-identity /usr/local/bin/git-identity
RUN chmod 0755 /usr/local/bin/git-identity
COPY tools/vim/.vimrc /home/node/.vimrc
RUN chown -R node:node /home/node/.config/tmux /home/node/.tmux /home/node/.vim /home/node/.vimrc \
    && runuser -u node -- env HOME=/home/node vim -Nu /home/node/.vimrc -n -es \
    -c 'PluginInstall!' -c 'qa!' \
    && runuser -u node -- env HOME=/home/node /home/node/.tmux/plugins/tpm/bin/install_plugins \
    && chown -R node:node /home/node/.config/tmux /home/node/.tmux /home/node/.vim /home/node/.vimrc

# Install opencode globally; pinning the version makes builds reproducible.
# V2 ships as @opencode/cli (see https://opencode.ai/v2). The V1 package was
# opencode-ai; @latest here tracks the newest V2 release.
# Pin an exact release (for example 2.0.31) for reproducible rebuilds.
ARG OPENCODE_VERSION=latest
RUN npm install -g @opencode/cli@${OPENCODE_VERSION}
ARG PI_VERSION=latest
RUN npm install -g --ignore-scripts @earendil-works/pi-coding-agent@${PI_VERSION}
RUN npm install -g @fission-ai/openspec@latest
LABEL org.opencontainers.image.title="oc-box" \
      org.opencontainers.image.version="${OPENCODE_VERSION}"

# Configure the global Git identity from the environment before running the
# requested command. The script delegates to the base image entrypoint.
ENTRYPOINT ["/usr/local/bin/git-identity"]

WORKDIR /workspace
ENV HOME=/home/node
USER node
