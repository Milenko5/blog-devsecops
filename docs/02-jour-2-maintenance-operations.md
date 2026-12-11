# Jour 2 — Exploitation, Dependabot, Identité visuelle & Runbook

La phase **Jour 2** couvre l'exploitation continue du blog **SysDev** : gestion des Pull Requests **Dependabot**, ajustement de l'identité visuelle (`sysdev.css`, logo, favicons), audits cryptographiques (**Cosign** / **SLSA** / **SBOM**) et dépannage.

---

## 1. Gouvernance des mises à jour automatiques (Dependabot groupé + Veille mardi)

Chaque lundi, `.github/dependabot.yml` vérifie l'ensemble des composants (y compris les **SHA-40** des Actions, les **digests `@sha256`** des images OCI et `.terraform.lock.hcl`) en regroupant les mises à jour par famille (`groups:`) :

| Écosystème | Cible surveillée | Groupement des PR |
| :--- | :--- | :--- |
| **`gomod`** | Thème **Blowfish v3** (`go.mod` / `go.sum`) | `chore(theme)` |
| **`docker` (`/`)** | **Hugo** (`ghcr.io/gohugoio/hugo`) & **Nginx** (`nginxinc/nginx-unprivileged`, tag + `@sha256`) | `chore(docker-prod)` |
| **`docker` (`/.devcontainer`)** | Images **Hugo**, **Go** & **Debian Bookworm** du Dev Container (`@sha256`) | 1 PR groupée `devcontainer-images` |
| **`devcontainers`** | Features Dev Container (`devcontainer.json` + `devcontainer-lock.json`) | 1 PR groupée `devcontainer-features` |
| **`github-actions`** | **SHA-40** de toutes les GitHub Actions (`.github/workflows/*.yml`) | 1 PR groupée `github-actions` |
| **`terraform`** | Provider **GitHub** d'OpenTofu (`terraform/providers.tf` + `.terraform.lock.hcl`) | 1 PR groupée `opentofu-providers` |

> **Note sur `"This branch is out-of-date with the base branch"` :** Tant que `strict_required_status_checks_policy = true` est actif dans `terraform/github.tf`, GitHub exige que chaque PR soit à jour avec le dernier commit de `main` avant fusion (utilise le bouton **Update branch** sur la PR suivante, ou passe `strict_required_status_checks_policy = false` dans `github.tf` si tu veux fusionner plusieurs PR indépendantes sans relancer la CI entre chaque).
>
> **Composants manuels du Dev Container (hors PROD) :** Dans `.devcontainer/Dockerfile`, `OPENTOFU_VERSION` (`1.13.11`, vérifiée par `SHA256SUMS`) et `DART_SASS_VERSION` (`1.85.1`) sont des arguments de build locaux à incrémenter ponctuellement selon tes besoins.

### Veille CVE continue sans publication (Cron du mardi)
Chaque **mardi à 07h00 UTC**, le workflow CI ré-exécute les scans (notamment **Grype** avec la dernière base CVE) sur `main` **sans pousser de nouvelle image vers GHCR/FluxCD**. En cas de nouvelle CVE `High`/`Critical` corrigible sur Alpine ou Nginx, l'échec du job t'alerte immédiatement par courriel.

---

## 2. Auditer les 3 preuves cryptographiques d'une image publiée

### 2.1. Signature Cosign Keyless de l'image
```bash
cosign verify ghcr.io/milenko5/blog-devsecops:latest \
  --certificate-oidc-issuer="https://token.actions.githubusercontent.com" \
  --certificate-identity-regexp="^https://github\.com/Milenko5/blog-devsecops/\.github/workflows/container-prod\.yml@refs/(heads/main|tags/v.*)$"
```

### 2.2. Attestation SBOM SPDX signée (Syft)
```bash
cosign verify-attestation ghcr.io/milenko5/blog-devsecops:latest \
  --type spdxjson \
  --certificate-oidc-issuer="https://token.actions.githubusercontent.com" \
  --certificate-identity-regexp="^https://github\.com/Milenko5/blog-devsecops/\.github/workflows/container-prod\.yml@refs/(heads/main|tags/v.*)$" \
  | jq -r '.payload' | base64 -d | jq '.predicate.packages[].name'
```

### 2.3. Attestation de provenance SLSA Build Level 3 (GitHub CLI)
```bash
gh attestation verify oci://ghcr.io/milenko5/blog-devsecops:latest --owner Milenko5
```

---

## 3. Personnalisation visuelle & Assistant `./startdev.sh`

- **Commandes rapides `./startdev.sh`** :
  - `./startdev.sh` : lance le serveur live en RAM (`--renderToMemory`, `--poll 700ms`, `--baseURL http://localhost:1313/`) après avoir nettoyé tout `.hugo_build.lock` orphelin.
  - `./startdev.sh --no-cache` : force `--disableFastRender --ignoreCache` lors d'ajustements CSS ou de configuration TOML.
  - `./startdev.sh new <slug>` : crée la branche Git `article/<slug>` (si sur `main`) et le Page Bundle `content/articles/<slug>/index.md`.
  - `./startdev.sh check` : pré-valide en local le build Hugo `production` en RAM et `tofu fmt -check`.
- **Palette de couleurs (`colorScheme = "sysdev"`)** : définie dans `assets/css/schemes/sysdev.css` au format RGB séparé par des virgules (`R, G, B`) exigé par Blowfish v3 (`--color-primary-*` rouge rubis facetté, `--color-neutral-*` acier forgé, `--color-secondary-*` cyan électrique `</>`).
- **Logo d'en-tête (`assets/img/logo.png`)** : image PNG `512 × 512` px transparente référencée par `logo = "img/logo.png"` dans `config/_default/languages.fr.toml` (toujours utiliser PNG/WebP, jamais SVG car Hugo Pipes utilise `.Resize`).
- **Favicons (`static/`)** : `favicon.ico` (multi-taille 16/32/48), `favicon-32x32.png`, `favicon-16x16.png`, `apple-touch-icon.png` (`180×180` sur fond `#101418`), `android-chrome-*.png` et `site.webmanifest`. *(Faire `Ctrl+Shift+R` dans Chrome après une modification de favicon pour purger le cache du navigateur).*

---

## 4. Runbook de dépannage (Troubleshooting DevSecOps)

### Problème 1 : Les modifications faites dans Obsidian ne rafraîchissent pas Chrome en direct
- **Cause :** Le projet étant stocké sur `/mnt/c/...`, les événements `inotify` de Windows ne traversent pas toujours WSL2 vers le conteneur Docker.
- **Solution :** Toujours démarrer l'aperçu via `./startdev.sh` (qui inclut automatiquement `--poll 700ms` et `--renderToMemory`).

### Problème 1 bis : Erreur de syntaxe Nginx lors d'une modification de `deploy/nginx/*.conf`
- **Garde-fou intégré :** Le `Dockerfile` PROD exécute `RUN nginx -t && rm -rf /tmp/*` sous `USER 101` dès le build CI (attention à toujours entourer de guillemets doubles `"..."` toute regex contenant des accolades `{m,n}` dans `default.conf`). Toute erreur de syntaxe Nginx échoue donc immédiatement sur la PR avant d'atteindre GHCR ou Kubernetes.

### Problème 2 : Clé GPG absente ou `git commit -S` échoue dans le Dev Container
- **Vérifications :**
  1. Vérifier que VS Code a bien été ouvert **depuis WSL** (`code .` dans WSL) avant *Reopen in Container*.
  2. Dans WSL, vérifier `gpg --list-secret-keys` et `gpgconf --launch gpg-agent`.
  3. Pour re-signer le dernier commit d'une branche de PR : `git commit --amend --no-edit -S && git push --force-with-lease`.

### Problème 3 : Échec du job `Conteneur : Build, SBOM (Syft) & Scan CVE (Grype)`
- **Cas A (Grype) :** Nouvelle CVE `High` ou `Critical` **avec correctif** (`only-fixed: true`) sur Alpine/Nginx → fusionner la PR Dependabot `chore(docker-prod)` ou relancer le build (`RUN apk upgrade --no-cache` dans `Dockerfile` récupère les derniers paquets Alpine patchés).
- **Cas B (Lychee) :** Lien interne, image de Page Bundle, ancre `#titre` ou lien externe Markdown en `404` → corriger le chemin indiqué dans le rapport Lychee.

### Problème 4 : Échec du job `Sécurité : Audit IaC & CI/CD (Checkov)` ou `IaC : Validation OpenTofu (HCL) & TFLint`
- **Solutions :**
  - Formatage HCL : exécuter `tofu fmt -recursive terraform` dans le Dev Container.
  - Checkov : consulter `.checkov.yaml` et le code `CKV_*` signalé dans les logs CLI du job.

### Problème 5 : Nouvelle GitHub Action bloquée par Zero-Trust
- **Cause :** `allowed_actions = "selected"` et `sha_pinning_required = true` dans `terraform/github.tf`.
- **Solution :** Épingler l'Action par son **SHA-40** dans le workflow et ajouter `"editeur/action@*"` dans `patterns_allowed` de `terraform/github.tf`, puis exécuter `tofu apply`.

### Problème 6 : L'image est publiée sur GHCR mais refusée sur le cluster FluxCD
- **Vérifications :** Tester `cosign verify` (section 2.1) en contrôlant la casse exacte `Milenko5/blog-devsecops` dans `certificateIdentityRegexp`, et vérifier la visibilité du package GHCR (**Public**, ou `imagePullSecrets` avec `read:packages` si privé).
