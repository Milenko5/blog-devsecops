# syntax=docker/dockerfile:1

# Stages sources épinglés par digest SHA-256 et suivis automatiquement par Dependabot
FROM ghcr.io/gohugoio/hugo:v0.170.1@sha256:4cc9f383086c0fba180efcf7132cf2f025969c462fedf5fcd2bf921915416797 AS hugo
FROM golang:1.23.6-bookworm@sha256:462f68e1109cc0415f58ba591f11e650b38e193fddc4a683a3b77d29be8bfb2c AS golang

FROM mcr.microsoft.com/devcontainers/base:bookworm@sha256:06701e75787b0b948709e803f95b42cabf37607b1c308c57471d6f0252149d87

ARG DART_SASS_VERSION=1.85.1
ARG OPENTOFU_VERSION=1.13.2

RUN apt-get update && export DEBIAN_FRONTEND=noninteractive && \
    apt-get -y install --no-install-recommends gnupg2 pinentry-curses unzip && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

# Récupération de Go et du binaire Hugo statique (CGO_ENABLED=0) depuis les images officielles
COPY --from=golang /usr/local/go /usr/local/go
RUN --mount=type=bind,from=hugo,source=/,target=/hugo-stage \
    cp /hugo-stage/usr/bin/hugo /usr/local/bin/hugo || cp /hugo-stage/usr/local/bin/hugo /usr/local/bin/hugo

# Installation d'OpenTofu + Vérification SHA-256 (Hard-Fail) (avec lien symbolique 'terraform' pour la compatibilité CLI)
RUN ARCHIVE="tofu_${OPENTOFU_VERSION}_linux_amd64.zip" \
    && BASE_URL="https://github.com/opentofu/opentofu/releases/download/v${OPENTOFU_VERSION}" \
    && curl -fsSLO "${BASE_URL}/${ARCHIVE}" \
    && curl -fsSLO "${BASE_URL}/tofu_${OPENTOFU_VERSION}_SHA256SUMS" \
    && sha256sum -c --ignore-missing "tofu_${OPENTOFU_VERSION}_SHA256SUMS" \
    && unzip "${ARCHIVE}" tofu \
    && mv tofu /usr/local/bin/tofu \
    && chmod +x /usr/local/bin/tofu \
    && ln -s /usr/local/bin/tofu /usr/local/bin/terraform \
    && rm -f "${ARCHIVE}" "tofu_${OPENTOFU_VERSION}_SHA256SUMS"

# Installation de Dart Sass (binaire glibc pour Debian Bookworm)
RUN ARCH=$(dpkg --print-architecture) && \
    case "${ARCH}" in \
        amd64) SASS_ARCH="x64" ;; \
        arm64) SASS_ARCH="arm64" ;; \
        *) echo "Architecture non supportée: ${ARCH}" && exit 1 ;; \
    esac && \
    curl -fsSL "https://github.com/sass/dart-sass/releases/download/${DART_SASS_VERSION}/dart-sass-${DART_SASS_VERSION}-linux-${SASS_ARCH}.tar.gz" | tar -C /usr/local -xz && \
    ln -s /usr/local/dart-sass/sass /usr/local/bin/sass

ENV PATH="/usr/local/go/bin:/home/vscode/go/bin:${PATH}"

USER vscode
