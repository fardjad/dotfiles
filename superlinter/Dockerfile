FROM ghcr.io/super-linter/super-linter:slim-latest
COPY --from=ghcr.io/jdx/mise:latest /usr/local/bin/mise /usr/local/bin/mise

ENV MISE_DATA_DIR=/opt/mise MISE_CONFIG_DIR=/opt/mise MISE_CACHE_DIR=/opt/mise/cache
# Floating Alpine packages follow the requested latest-tools policy.
# hadolint ignore=DL3018
RUN apk add --no-cache zsh \
    && mise use --global uv@latest taplo@latest stylua@latest pypi:zensical@latest \
    && ln -s "$(mise which taplo)" /usr/local/bin/taplo \
    && ln -s "$(mise which stylua)" /usr/local/bin/stylua \
    && ln -s "$(mise which zensical)" /usr/local/bin/zensical \
    && git clone --depth 1 https://github.com/mattmc3/antidote.git /opt/dotfiles-test/opt/antidote/share/antidote

COPY super-linter-extra.py /usr/local/bin/dotfiles-lint-extra
