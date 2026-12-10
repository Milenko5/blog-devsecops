# Jour 2 — Exploitation, Dependabot, Audits Cosign/SLSA & Runbook

La phase **Jour 2** couvre la vie opérationnelle du blog : traitement des Pull Requests groupées **Dependabot**, vérification des signatures **Cosign** / **SLSA** et des **SBOM Syft**, veille CVE hebdomadaire et résolution des blocages de sécurité (**Gitleaks**, **Checkov**, **Lychee**, **Grype**, **GPG**, **FluxCD**).

---

## 1. Gouvernance des mises à jour automatiques (Dependabot groupé + Veille mardi)

Chaque lundi, `.github/dependabot.yml` vérifie l'ensemble des composants (y compris les **SHA-40** des Actions et les **digests `@sha256`** des images OCI) et regroupe les mises à jour (`groups:`) pour éviter les rebases en cascade :

| Écosystème | Cible surveillée | Groupement des PR |
| :--- | :--- | :--- |
| **`gomod`** | Thème **Blowfish v3** (`go.mod` / `go.sum`) | `chore(theme)` |
| **`docker` (`/`)** | **Hugo** (`ghcr.io/gohugoio/hugo`) & **Nginx** (`nginxinc/nginx-unprivileged`, tag + `@sha256`) | `chore(docker-prod)` |
| **`docker` (`/.devcontainer`)** | Images **Hugo**, **Go** & **Debian Bookworm** du Dev Container (`@sha256`) | 1 PR groupée `devcontainer-images` |
| **`devcontainers`** | Features Dev Container (`devcontainer.json` + `devcontainer-lock.json`) | 1 PR groupée `devcontainer-features` |
| **`github-actions`** | **SHA-40** de toutes les GitHub Actions (`.github/workflows/*.yml`) | 1 PR groupée `github-actions` |
| **`terraform`** | Provider **GitHub** d'OpenTofu (`.devcontainer/terraform/providers.tf`) | 1 PR groupée `opentofu-providers` |

> **Composants manuels du Dev Container (hors PROD) :** Dans `.devcontainer/Dockerfile`, les versions `OPENTOFU_VERSION` (`1.13.2`, vérifiée par `SHA256SUMS`) et `DART_SASS_VERSION` (`1.85.1`) sont des arguments de build locaux à incrémenter ponctuellement lorsque tu souhaites monter de version majeure/mineure d'OpenTofu en DEV.

### Veille CVE continue sans publication (Cron du mardi)
Chaque **mardi à 07h00 UTC**, le workflow CI ré-exécute les scans (notamment **Grype** avec la dernière base de vulnérabilités) sur le code de `main` **sans pousser de nouvelle image vers GHCR/FluxCD**. Si une nouvelle CVE `High`/`Critical` corrigible vient d'être publiée sur Alpine ou Nginx entre deux articles, le workflow échoue et GitHub t'alerte immédiatement par courriel.

---

## 2. Auditer les preuves cryptographiques d'une image publiée

Depuis un poste disposant de `cosign`, `gh` et `jq`, tu peux vérifier les 3 preuves attachées à chaque image publiée sur GHCR :

### 2.1. Vérifier la signature Cosign Keyless de l'image
```bash
cosign verify ghcr.io/<ton-pseudo>/<ton-depot>:latest \
  --certificate-oidc-issuer="https://token.actions.githubusercontent.com" \
  --certificate-identity-regexp="^https://github\.com/<ton-pseudo>/<ton-depot>/\.github/workflows/container-prod\.yml@refs/(heads/main|tags/v.*)$"
```

### 2.2. Vérifier et extraire l'attestation SBOM SPDX signée (Syft)
```bash
cosign verify-attestation ghcr.io/<ton-pseudo>/<ton-depot>:latest \
  --type spdxjson \
  --certificate-oidc-issuer="https://token.actions.githubusercontent.com" \
  --certificate-identity-regexp="^https://github\.com/<ton-pseudo>/<ton-depot>/\.github/workflows/container-prod\.yml@refs/(heads/main|tags/v.*)$" \
  | jq -r '.payload' | base64 -d | jq '.predicate.packages[].name'
```

### 2.3. Vérifier l'attestation de provenance SLSA Build Level 3 (GitHub CLI)
```bash
gh attestation verify oci://ghcr.io/<ton-pseudo>/<ton-depot>:latest --owner <ton-pseudo>
```

---

## 3. Opérations éditoriales & personnalisation Hugo dans la durée

- **Test de build PROD sans polluer le disque :** utilise `hugo --environment production --gc --minify --renderToMemory` dans le Dev Container pour tester la compilation de production en RAM sans créer de dossier `public/` local.
- **Ajout ultérieur de dossiers Hugo (`assets/`, `static/`, `layouts/`) :** consulte le tableau de référence dans `docs/00-jour-0-initialisation.md` (§ 2.1). Dès qu'un fichier y est créé et commité, Hugo et le `Dockerfile` PROD l'intègrent automatiquement.
- **Mise à jour d'un article publié :** ajoute `lastmod: YYYY-MM-DD` dans son front matter (`showDateUpdated = true` est déjà activé) via une PR signée.

---

## 4. Runbook de dépannage (Troubleshooting DevSecOps)

### Problème 1 : Fusion de la PR bloquée car un commit est marqué `Unverified`
- **Causes possibles :** commit créé sans signature GPG, clé publique absente de **GitHub → Settings → SSH and GPG keys**, ou `user.email` différent de l'adresse vérifiée du compte GitHub.
- **Solution :** Sur ta branche de travail (autorisé sur les branches de PR, interdit sur `main`) :
  ```bash
  export GPG_TTY=$(tty)
  git commit --amend --no-edit -S
  git push --force-with-lease
  ```

### Problème 2 : Échec du job `Conteneur : Build, SBOM (Syft) & Scan CVE (Grype)`
- **Cas A (Grype) :** Une CVE `High` ou `Critical` **avec correctif disponible** (`only-fixed: true`) affecte `nginxinc/nginx-unprivileged`.
  - *Solution :* Fusionner la PR Dependabot `chore(docker-prod)` mettant à jour le tag ou le digest `@sha256` de `nginxinc/nginx-unprivileged`.
- **Cas B (Lychee) :** Un lien interne, une image de Page Bundle, une ancre `#titre` dans le HTML compilé ou une URL externe dans un fichier Markdown renvoie `404`.
  - *Solution :* Corriger le lien cassé indiqué dans les logs de l'étape Lychee (ou ajouter un domaine anti-bot légitime aux options `--exclude` de Lychee).

### Problème 3 : Échec du job `Sécurité : Audit IaC & CI/CD (Checkov)` ou `IaC : Validation OpenTofu (HCL) & TFLint`
- **Causes courantes :**
  - Formatage HCL non canonique dans `.devcontainer/terraform/` → lancer `tofu fmt -recursive .devcontainer/terraform` dans le Dev Container.
  - Règle Checkov `CKV_*` en échec (tag Docker non épinglé, permissions excessives ou interpolation `${{ ... }}` directe dans un `run:` GitHub Actions).

### Problème 4 : Nouvelle GitHub Action bloquée au lancement du workflow
- **Cause :** Le dépôt impose `allowed_actions = "selected"` et `sha_pinning_required = true` dans `.devcontainer/terraform/github.tf`.
- **Solution :**
  1. Épingler la nouvelle Action par son **SHA-40 de commit** (`uses: editeur/action@<sha40> # vX.Y.Z`),
  2. Ajouter `"editeur/action@*"` dans `patterns_allowed` de `github.tf` et appliquer avec `tofu apply`.

### Problème 5 : L'image est publiée sur GHCR mais refusée sur le cluster FluxCD
- **Vérifications :**
  1. Tester `cosign verify` (section 2.1) en vérifiant la casse exacte de `<Owner>/<Repo>` dans `certificateIdentityRegexp`.
  2. Vérifier la visibilité du package GHCR (**Public**, ou `imagePullSecrets` avec `read:packages` si privé).

### Problème 6 : Incompatibilité Hugo / Blowfish sur une PR Dependabot
- **Cause :** Une PR `chore(theme)` monte Blowfish v3 vers une version exigeant un Hugo plus récent dont la PR `chore(docker-prod)` est ouverte en parallèle.
- **Solution :** Fusionner d'abord la PR `chore(docker-prod)` mettant à jour `ghcr.io/gohugoio/hugo`, puis commenter `@dependabot rebase` sur la PR `chore(theme)`.
