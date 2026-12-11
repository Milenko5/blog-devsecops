# Blog SysDev — Hugo & Blowfish v3 (DevSecOps : WSL Dev Container, Cosign & FluxCD)

Ce dépôt (format Git **SHA-256**) contient le code source éditorial et la chaîne de construction OCI du blog **SysDev** (**Hugo `0.172.0`** + **Blowfish v3**, palette sur-mesure `sysdev`), conçu selon une architecture **DevSecOps Zero-Trust** de bout en bout :

- **DEV (Local via WSL + Obsidian)** : VS Code **Dev Container** (`.devcontainer/`) lancé depuis **WSL** sur le coffre Obsidian (`/mnt/c/...`), piloté par **`./startdev.sh`** (serveur en RAM `:1313` + `--poll 700ms`, création de branches/articles, pré-validation PR), avec import auto de `~/.gitconfig` / `~/.ssh` / `gpg-agent` WSL, `.env` et **OpenTofu `1.13.11`**.
- **Gouvernance Git Zero-Trust (`terraform/`)** : Dépôt géré via OpenTofu (state chiffré AES-GCM, `.terraform.lock.hcl` versionné) — **aucun `bypass_actors`**, **PR et commits signés exigés**, **liste blanche stricte d'Actions + `sha_pinning_required = true`** et **4 portes CI liées à l'App ID officiel GitHub Actions (`15368`)**.
- **Chaîne CI/CD Zero-TOCTOU & Supply Chain (`.github/workflows/container-prod.yml`)** :
  1. **Gitleaks** : détection bloquante de secrets sur l'intégralité de l'historique Git,
  2. **OpenTofu & TFLint** : vérification du formatage HCL, validation du schéma IaC et linting,
  3. **Checkov** (`.checkov.yaml`) : audit statique du `Dockerfile` PROD, du code OpenTofu et des workflows GitHub Actions,
  4. **Build unique + Lychee** : compilation unique en archive binaire non-root et double vérification des liens/images internes & externes,
  5. **Syft & Grype** : génération du **SBOM SPDX** et blocage des CVE `High` / `Critical` corrigibles (`--only-fixed`, + ré-audit automatique chaque mardi),
  6. **Promotion GHCR, Cosign Keyless & SLSA L3** : push de l'archive exacte vérifiée (`nginxinc/nginx-unprivileged:1.31.7-alpine-slim` épinglée `@sha256` + `apk upgrade` + validation `nginx -t` au build, CSP A+), signature **Cosign Keyless** du digest + attestation SBOM + provenance **SLSA Build Level 3**.
- **PROD (Kubernetes via FluxCD)** : déployé par ton dépôt GitOps **FluxCD** dédié, uniquement après validation de la signature **Cosign**.
- **Maintenance automatisée** : Pull Requests hebdomadaires groupées **Dependabot** sur Hugo, Blowfish v3, Nginx, Go, Dev Container, providers OpenTofu et GitHub Actions.

## Documentation du projet

La documentation est rangée dans [`docs/`](./docs/) (exclue du site Hugo et de l'image PROD, consultable directement dans VS Code et Obsidian) :

1. **[Jour 0 — Architecture DevSecOps, Intégration WSL & Initialisation](./docs/00-jour-0-initialisation.md)**
   Architecture DEV (WSL + `/mnt/c`) vs PROD, arborescence et référence des dossiers Hugo, identité visuelle `sysdev`, gouvernance OpenTofu Zero-Trust et matrice CI/CD.
2. **[Jour 1 — Guide : Rédiger (WSL / Obsidian), ouvrir une PR signée et raccorder FluxCD](./docs/01-guide-premier-article-et-publication.md)**
   Flux quotidien de rédaction d'un article dans `content/articles/`, formats d'images recommandés, PR signée GPG et paramètres OIDC **Cosign** pour **FluxCD**.
3. **[Jour 2 — Exploitation, Dependabot, Audits Cosign/SLSA & Runbook](./docs/02-jour-2-maintenance-operations.md)**
   Gestion des PR Dependabot, personnalisation visuelle (`sysdev.css`, logo, favicons), audits cryptographiques (`cosign`, `gh attestation`) et dépannage.
4. **[Stratégie éditoriale (COPE : Blog auto-hébergé & LinkedIn)](./docs/Publication.md)**
   Notes sur l'articulation entre articles complets auto-hébergés et capsules LinkedIn.

## Commandes essentielles

```bash
# 1. Depuis un terminal WSL : ouvrir le projet dans VS Code puis "Reopen in Container"
cd "/mnt/c/Users/icpvs/OneDrive/Documents/Obsidian Vault/test/1_Projets/Blog"
code .

# 2. Dans le Dev Container : lancer le serveur live (RAM + polling Obsidian)
./startdev.sh
./startdev.sh --no-cache       # Forcer un rechargement complet après modification CSS/config

# 3. Créer d'un seul coup la branche Git 'article/<slug>' + le Page Bundle de l'article
./startdev.sh new mon-nouvel-article

# 4. Pré-valider localement le build PROD (en RAM) + le formatage OpenTofu avant PR
./startdev.sh check
```
