# syntax=docker/dockerfile:1

# Stages sources épinglés par digest SHA-256 et suivis automatiquement par Dependabot
FROM ghcr.io/gohugoio/hugo:v0.172.0@sha256:768adeb250cd6eabadd54012cc7aaf9ab2d98fe9f9fd08c6976cd6a77a068e49 AS hugo
FROM golang:1.27.0-bookworm@sha256:ded31c68586d2e49e760acc2e65a884b23d032e9bbbed0ae0c55abd3fcaf4452 AS golang

FROM mcr.microsoft.com/devcontainers/base:bookworm@sha256:06701e75787b0b948709e803f95b42cabf37607b1c308c57471d6f0252149d87

ARG DART_SASS_VERSION=1.85.1
ARG OPENTOFU_VERSION=1.13.11

RUN apt-get update && export DEBIAN_FRONTEND=noninteractive && \
    apt-get -y install --no-install-recommends gnupg2 pinentry-curses unzip && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

# Récupération de Go et du binaire Hugo statique (CGO_ENABLED=0) depuis les images officielles
COPY --from=golang /usr/local/go /usr/local/go
RUN --mount=type=bind,from=hugo,source=/,target=/hugo-stage \
    cp /hugo-stage/usr/bin/hugo /usr/local/bin/hugo || cp /hugo-stage/usr/local/bin/hugo /usr/local/bin/hugo

# Installation d'OpenTofu + Vérification SHA-256 (Hard-Fail) (avec lien symbolique 'terraform' pour la compatibilité CLI)
RUN ARCH="$(dpkg --print-architecture)" \
    && ARCHIVE="tofu_${OPENTOFU_VERSION}_linux_${ARCH}.zip" \
    && BASE_URL="https://github.com/opentofu/opentofu/releases/download/v${OPENTOFU_VERSION}" \
    && curl -fsSLO "${BASE_URL}/${ARCHIVE}" \
    && curl -fsSLO "${BASE_URL}/tofu_${OPENTOFU_VERSION}_SHA256SUMS" \
    && sha256sum -c --ignore-missing "tofu_${OPENTOFU_VERSION}_SHA256SUMS" \
    && unzip "${ARCHIVE}" tofu \
    && mv tofu /usr/local/bin/tofu \
    && chmod 0755 /usr/local/bin/tofu \
    && ln -sf /usr/local/bin/tofu /usr/local/bin/terraform \
    && rm -f "${ARCHIVE}" "tofu_${OPENTOFU_VERSION}_SHA256SUMS" \
    && /usr/local/bin/tofu version

# Installation de Dart Sass (binaire glibc pour Debian Bookworm)
RUN ARCH=$(dpkg --print-architecture) && \
    case "${ARCH}" in \
        amd64) SASS_ARCH="x64" ;; \
        arm64) SASS_ARCH="arm64" ;; \
        *) echo "Architecture non supportée: ${ARCH}" && exit 1 ;; \
    esac && \
    curl -fsSL "https://github.com/sass/dart-sass/releases/download/${DART_SASS_VERSION}/dart-sass-${DART_SASS_VERSION}-linux-${SASS_ARCH}.tar.gz" | tar -C /usr/local -xz && \
    ln -sf /usr/local/dart-sass/sass /usr/local/bin/sass

# Chargement automatique de .env à l'ouverture de chaque terminal (Bash / Zsh, tolérant aux fins de ligne CRLF Windows)
RUN cat <<'EOF' > /usr/local/share/load-workspace-env.sh
_load_workspace_dotenv() {
    local env_file=""
    if [ -n "${WORKSPACE_FOLDER:-}" ] && [ -f "${WORKSPACE_FOLDER}/.env" ]; then
        env_file="${WORKSPACE_FOLDER}/.env"
    elif [ -f "${PWD}/.env" ]; then
        env_file="${PWD}/.env"
    else
        local git_root
        git_root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
        if [ -n "${git_root}" ] && [ -f "${git_root}/.env" ]; then
            env_file="${git_root}/.env"
        else
            for f in /workspaces/*/.env; do
                if [ -f "$f" ]; then
                    env_file="$f"
                    break
                fi
            done
        fi
    fi
    if [ -n "${env_file}" ] && [ -r "${env_file}" ]; then
        local tmp_env
        tmp_env="$(mktemp)"
        tr -d '\r' < "${env_file}" > "${tmp_env}"
        set -a
        . "${tmp_env}"
        set +a
        rm -f "${tmp_env}"
    fi
}
_load_workspace_dotenv
unset -f _load_workspace_dotenv
EOF
RUN chmod 0644 /usr/local/share/load-workspace-env.sh \
    && echo '[ -r /usr/local/share/load-workspace-env.sh ] && . /usr/local/share/load-workspace-env.sh' >> /etc/bash.bashrc \
    && if [ -f /etc/zsh/zshrc ]; then echo '[ -r /usr/local/share/load-workspace-env.sh ] && . /usr/local/share/load-workspace-env.sh' >> /etc/zsh/zshrc; fi \
    && ln -sf /usr/local/share/load-workspace-env.sh /etc/profile.d/load-workspace-env.sh

ENV PATH="/usr/local/bin:/usr/local/go/bin:/home/vscode/go/bin:${PATH}"

USER vscode
