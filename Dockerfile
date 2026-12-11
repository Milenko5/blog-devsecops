# syntax=docker/dockerfile:1

# ==============================================================================
# Stage 1 : Builder officiel Hugo épinglé par digest immuable SHA-256
# Tourne nativement en non-root (hugo:hugo) dans /project
# ==============================================================================
FROM ghcr.io/gohugoio/hugo:v0.172.0@sha256:768adeb250cd6eabadd54012cc7aaf9ab2d98fe9f9fd08c6976cd6a77a068e49 AS builder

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
# Stage 2 : Runtime PROD minimaliste (alpine-slim) & non-root épinglé @sha256
# Retire les modules C dynamiques inutiles (xslt/gd/njs) et applique les patchs CVE Alpine
# ==============================================================================
FROM nginxinc/nginx-unprivileged:1.31.7-alpine-slim@sha256:a8cb0f33d51fa107c96fd2bd3a71aaf564ec131e9d2bdf8700944f0ed8b170d7 AS runtime

# Application des derniers correctifs de sécurité Alpine disponibles avant retour en non-root (UID 101)
USER root
RUN apk upgrade --no-cache

# Copie de la configuration Nginx durcie (CSP + headers A+ + cache granulaire)
COPY deploy/nginx/security-headers.conf /etc/nginx/snippets/security-headers.conf
COPY deploy/nginx/default.conf /etc/nginx/conf.d/default.conf

# Copie uniquement des fichiers statiques compilés depuis le stage builder
COPY --from=builder --chown=101:101 /project/public /usr/share/nginx/html

USER 101

# Validation syntaxique Nginx et permissions non-root dès le build CI (Zéro crash au déploiement K8s)
RUN nginx -t && rm -rf /tmp/*

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD wget -qO- http://127.0.0.1:8080/healthz >/dev/null || exit 1
