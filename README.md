# Blog Hugo — Thème Blowfish v3 (DevSecOps : Dev Container, Cosign & FluxCD)

Ce dépôt contient le code source éditorial et la chaîne de construction OCI du blog (**Hugo `0.170.1`** + **Blowfish v3**), conçu selon une architecture **DevSecOps** de bout en bout :

- **DEV (Local)** : VS Code **Dev Container** (`.devcontainer/`) avec aperçu en direct (`:1313`), **OpenTofu `1.13.2`** et signature GPG des commits.
- **Gouvernance Git Zero-Trust (`terraform/`)** : Dépôt géré via OpenTofu (state chiffré AES-GCM) — **aucun `bypass_actors`**, **PR et commits signés exigés**, **liste blanche stricte d'Actions + `sha_pinning_required = true`** et **4 portes CI liées à l'App ID officiel GitHub Actions (`15368`)**.
- **Chaîne CI/CD Zero-TOCTOU & Supply Chain (`.github/workflows/container-prod.yml`)** :
  1. **Gitleaks** : détection bloquante de secrets sur l'intégralité de l'historique Git,
  2. **OpenTofu & TFLint** : vérification du formatage HCL, validation du schéma IaC et linting,
  3. **Checkov** : audit statique du `Dockerfile` PROD, du code OpenTofu et des workflows GitHub Actions,
  4. **Build unique + Lychee** : compilation unique en archive binaire et vérification des liens/images internes & externes,
  5. **Syft & Grype** : génération du **SBOM SPDX** et blocage des CVE `High` / `Critical` corrigibles (`--only-fixed`, + ré-audit automatique chaque mardi),
  6. **Promotion GHCR, Cosign Keyless & SLSA L3** : push de l'archive exacte vérifiée (`nginxinc/nginx-unprivileged:1.29.8-alpine-slim` épinglée `@sha256` + `apk upgrade`, CSP A+), signature **Cosign Keyless** du digest + attestation SBOM + provenance **SLSA Build Level 3**.
- **PROD (Kubernetes via FluxCD)** : déployé par ton dépôt GitOps **FluxCD** dédié, uniquement après validation de la signature **Cosign**.
- **Maintenance automatisée** : Pull Requests hebdomadaires **Dependabot** sur Hugo, Blowfish v3, Nginx, Go, Dev Container et GitHub Actions.

## Documentation du projet

La documentation est rangée dans [`docs/`](./docs/) (exclue du site Hugo et de l'image PROD, consultable dans VS Code et Obsidian) :

1. **[Jour 0 — Architecture DevSecOps, Protection Git & Initialisation](./docs/00-jour-0-initialisation.md)**
   Règles de protection de la branche `main` (PR + commits signés + status checks requis), architecture DEV vs PROD, pipeline Checkov/Syft/Grype/Cosign et Dependabot.
2. **[Jour 1 — Guide : Écrire via PR signée et raccorder FluxCD + Cosign](./docs/01-guide-premier-article-et-publication.md)**
   Flux de rédaction sur branche dédiée avec commits signés, ouverture de la PR, tags générés sur GHCR et paramètres exacts d'identité OIDC **Cosign** à renseigner côté **FluxCD**.
3. **[Jour 2 — Exploitation, Dependabot, Audits Cosign/SBOM & Runbook](./docs/02-jour-2-maintenance-operations.md)**
   Traitement des PR Dependabot sous branche protégée, inspection des signatures et attestations SBOM Cosign, et résolution d'incidents (GPG, Checkov, Grype, FluxCD).
4. **[Stratégie éditoriale (COPE : Blog auto-hébergé & LinkedIn)](./docs/Publication.md)**
   Notes sur l'articulation entre articles complets auto-hébergés et capsules LinkedIn.

## Commandes essentielles (dans le Dev Container)

```bash
# Prévisualiser le blog en local avec les brouillons (http://localhost:1313)
hugo server --bind 0.0.0.0 --navigateToChanged

# Créer une branche et un nouvel article (format Page Bundle)
git switch -c post/mon-nouvel-article
hugo new content posts/mon-nouvel-article/index.md

# Tester localement la compilation de production avant de pousser la PR
hugo --environment production --gc --minify
```
