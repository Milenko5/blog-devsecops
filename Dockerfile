# syntax=docker/dockerfile:1

# ==============================================================================
# Stage 1 : Builder officiel Hugo épinglé par digest immuable SHA-256
# Tourne nativement en non-root (hugo:hugo) dans /project
# ==============================================================================
FROM ghcr.io/gohugoio/hugo:v0.170.1@sha256:4cc9f383086c0fba180efcf7132cf2f025969c462fedf5fcd2bf921915416797 AS builder

WORKDIR /project

# Mise en cache et vérification cryptographique du module Blowfish v3 (go.sum)
COPY --chown=hugo:hugo go.mod go.sum ./
COPY --chown=hugo:hugo config/ ./config/
RUN hugo mod graph && hugo mod verify

# Copie des sources Hugo présentes (filtrées par .dockerignore : content/, archetypes/,
# ainsi que assets/, static/, layouts/, data/ ou i18n/ dès qu'ils contiennent des fichiers)
COPY --chown=hugo:hugo . .

# URL publique optionnelle au build (ex: --build-arg BASE_URL=https://blog.exemple.com/)
ARG BASE_URL=""
RUN if [ -n "${BASE_URL}" ]; then \
        hugo --environment production --gc --minify --cleanDestinationDir --baseURL "${BASE_URL}"; \
    else \
        hugo --environment production --gc --minify --cleanDestinationDir; \
    fi

# ==============================================================================
# Stage 2 : Runtime PROD non-root épinglé par digest immuable SHA-256
# Suivi automatiquement par Dependabot (y compris rebuilds sécurité Alpine in-place)
# ==============================================================================
FROM nginxinc/nginx-unprivileged:1.29.8-alpine@sha256:0c79d56aee561a1d81c63f00eee5fb5fe29279560cdc55e91425133104c7fbe6 AS runtime

# Copie de la configuration Nginx durcie (CSP + headers A+ + cache granulaire)
COPY deploy/nginx/security-headers.conf /etc/nginx/snippets/security-headers.conf
COPY deploy/nginx/default.conf /etc/nginx/conf.d/default.conf

# Copie uniquement des fichiers statiques compilés depuis le stage builder
COPY --from=builder --chown=101:101 /project/public /usr/share/nginx/html

USER 101

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD wget -qO- http://127.0.0.1:8080/healthz >/dev/null || exit 1
