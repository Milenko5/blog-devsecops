# Jour 0 — Architecture DevSecOps, Intégration WSL & Initialisation

La phase **Jour 0** définit l'architecture du blog **SysDev**, l'intégration fluide entre **WSL / Dev Container / Obsidian**, le verrouillage cryptographique de la chaîne logistique logicielle (*Software Supply Chain*) jusqu'à **FluxCD**, et la gouvernance Zero-Trust du dépôt GitHub (format d'objets **SHA-256**) par **OpenTofu**.

---

## 1. Séparation des environnements (DEV WSL vs Pipeline CI vs Cluster FluxCD)

| Maillon | Environnement / Outil | Rôle et garanties de sécurité |
| :--- | :--- | :--- |
| **DEV (Local)** | **WSL** → VS Code Dev Container (`.devcontainer/`) | Rédaction Markdown sur `:1313` (`--poll 700ms` compatible Obsidian `/mnt/c`), import auto de `~/.gitconfig`, `~/.ssh`, `gpg-agent` et `.env`, gestion IaC via **OpenTofu `1.13.11`** |
| **Contrôle d'entrée (PR)** | GitHub Ruleset + **Gitleaks**, **OpenTofu/TFLint**, **Checkov**, **Lychee**, **Syft**, **Grype** | Dépôt Git **SHA-256**, interdiction de push direct sur `main` (zéro `bypass_actors`), commits signés obligatoires, 4 checks requis liés à l'App ID `15368` |
| **Release OCI** | GitHub Actions → **GHCR** + **Cosign** + **SLSA L3** | Promotion binaire **Zéro-TOCTOU** de l'image `nginxinc/nginx-unprivileged:1.31.7-alpine-slim` (`UID 101`, `:8080`, `apk upgrade`, validation `nginx -t`, CSP A+), signature Keyless OIDC + SBOM SPDX + provenance SLSA |
| **PROD (Cluster)** | Dépôt GitOps **FluxCD** externe → **Kubernetes** | Réconciliation automatique vers Kubernetes **uniquement** si la signature Cosign Keyless de l'image correspond à ce dépôt/workflow |

---

## 2. Arborescence active du dépôt

```text
Blog/
├── .devcontainer/                  # Environnement DEV local lancé depuis WSL
│   ├── Dockerfile                  # Debian Bookworm + Hugo, Go (@sha256), OpenTofu 1.13.11, Dart Sass, auto-.env & sync Git
│   ├── devcontainer.json           # Port 1313, prepare-host-git.sh, montage RO cache Git/SSH, extensions
│   ├── devcontainer-lock.json      # Verrouillage SHA-256 officiel de la feature Dev Container (git:1)
│   └── prepare-host-git.sh         # Détection automatique ~/.gitconfig (WSL / XDG / Windows) & réveil gpg-agent
├── terraform/                      # Gouvernance Zero-Trust du dépôt GitHub en IaC (OpenTofu)
│   ├── github.tf                   # Dépôt, topics SEO, permissions Actions, SHA-pinning & Rulesets
│   ├── providers.tf                # Provider integrations/github v6 + chiffrement d'état AES-GCM
│   ├── variables.tf                # Phrase secrète (>= 16 car.) & toggle Secret Scanning GitHub
│   └── .terraform.lock.hcl         # Sommes cryptographiques multi-plateformes du provider GitHub (versionné)
├── .github/
│   ├── dependabot.yml              # PR hebdomadaires groupées (Blowfish, Hugo, Nginx, Go, Actions, Tofu)
│   └── workflows/
│       └── container-prod.yml      # Pipeline Zero-TOCTOU (Actions épinglées SHA-40) + scan mardi 07h
├── archetypes/
│   └── default.md                  # Modèle de front matter pour `hugo new content`
├── assets/                         # Ressources traitées par Hugo Pipes
│   ├── css/schemes/sysdev.css      # Palette sur-mesure SysDev (rouge rubis, acier forgé, cyan </>)
│   └── img/logo.png                # Blason SysDev optimisé (512×512 PNG transparent)
├── config/
│   ├── _default/                   # Config Blowfish v3 (colorScheme = "sysdev", layout = "landing", menus FR)
│   ├── development/                # Surcharges DEV automatiques (`buildDrafts = true`, `buildFuture = true`)
│   └── production/                 # Surcharges PROD automatiques (`layoutSwitcher = false`, zéro brouillon)
├── content/                        # Contenus Markdown (`_index.md` Landing v3 + `articles/<slug>/index.md`)
├── deploy/
│   └── nginx/                      # Configuration serveur web du conteneur PROD (:8080)
│       ├── default.conf            # VirtualHost non-root, Gzip, cache granulaire, 404 Blowfish, /healthz
│       └── security-headers.conf   # CSP calibrée Blowfish v3, COOP, nosniff, SAMEORIGIN, Permissions-Policy
├── docs/                           # Documentation Jour 0 / Jour 1 / Jour 2 & notes (exclue de l'image PROD)
├── static/                         # Favicons multi-formats du blason SysDev + site.webmanifest PWA
├── startdev.sh                     # Assistant CLI local (serveur Hugo RAM + polling, création article, check PR)
├── .checkov.yaml                   # Configuration déclarative Checkov (dockerfile, github_actions, terraform)
├── Dockerfile                      # Build multi-stage PROD non-root épinglé @sha256 + test `nginx -t` au build
├── .dockerignore                   # Exclut `.git`, `.devcontainer`, `terraform`, `docs/`, `.env*`, `public/`
├── .gitignore                      # Exclut `public/`, `resources/_gen/`, `.hugo_build.lock`, `.env*`, `.tfstate*`
├── go.mod / go.sum                 # Verrouillage cryptographique du module Blowfish v3 (`v3.11.0`)
└── README.md                       # Point d'entrée du dépôt
```

### 2.1. Trace & référence des dossiers Hugo (présents vs optionnels à la demande)

Le `Dockerfile` PROD copie dynamiquement les sources Hugo filtrées par `.dockerignore`. Les dossiers vides inutiles ont été retirés (Git ne suivant pas les dossiers vides) et peuvent être créés à tout moment dès qu'un fichier y est déposé :

| Dossier Hugo | Statut actuel | Rôle et usage dans ce projet |
| :--- | :--- | :--- |
| **`content/`** | **Actif** | Contient la page d'accueil `content/_index.md` et tous tes billets au format Page Bundle sous `content/articles/<nom-article>/index.md`. |
| **`config/`** | **Actif** | Configuration découpée par environnement (`_default/`, `development/`, `production/`). |
| **`archetypes/`** | **Actif** | Modèle utilisé par `hugo new content articles/<slug>/index.md`. |
| **`assets/`** | **Actif** | Ressources transformées par *Hugo Pipes* : contient `assets/img/logo.png` (`512×512`), la palette `assets/css/schemes/sysdev.css`, et accueillera au besoin `assets/img/avatar.png` ou `assets/css/custom.css`. |
| **`static/`** | **Actif** | Fichiers copiés bruts à la racine `/` : contient toute la suite de favicons du blason SysDev (`favicon.ico`, `favicon-32x32.png`, `apple-touch-icon.png`, `site.webmanifest`, etc.). |
| **`layouts/`** | Optionnel *(absent tant que vide)* | À créer uniquement si tu veux surcharger un template HTML de Blowfish v3 (ex. `layouts/partials/extend-head.html` ou `layouts/shortcodes/...`). |
| **`i18n/`** | Optionnel *(absent tant que vide)* | À créer uniquement pour surcharger une traduction française du thème via `i18n/fr.yaml`. |
| **`data/`** | Optionnel *(absent tant que vide)* | À créer uniquement pour alimenter des shortcodes personnalisés avec des données YAML/JSON/TOML. |
| **`themes/`** | **Obsolète (ne pas recréer)** | Remplacé par **Hugo Modules** (`config/_default/module.toml` + `go.mod` / `go.sum`). |

### 2.2. Fonctionnement hybride WSL + Coffre Obsidian (`/mnt/c/...`)

Le projet réside dans `/mnt/c/Users/icpvs/OneDrive/Documents/Obsidian Vault/...` afin de rester éditable dans **Obsidian**, tout en ouvrant le **Dev Container depuis WSL** où vivent tes clés et ta configuration :

1. **Réveil GPG automatique (`initializeCommand`)** : exécute `gpgconf --launch gpg-agent` dans WSL avant l'attachement du conteneur pour garantir le transfert du socket GPG vers `/home/vscode/.gnupg`.
2. **Synchronisation Git & SSH sans pollution (`mounts` + `postStartCommand`)** : monte `~/.gitconfig` et `~/.ssh` de WSL en **lecture seule** et exécute `/usr/local/bin/sync-host-git.sh` pour configurer `/home/vscode/.gitconfig` et appliquer les permissions strictes `0700`/`0600` sur `/home/vscode/.ssh`.
3. **Chargement automatique de `.env` & `GPG_TTY` dynamique** : `/usr/local/share/load-workspace-env.sh` exporte automatiquement les variables de `.env` (en nettoyant les éventuels `CRLF` Windows) et règle `GPG_TTY=$(tty)` dans chaque nouvel onglet de terminal.
4. **Détection des sauvegardes Obsidian (`--poll 700ms`)** : passer `--poll 700ms` à `hugo server` contourne l'absence de propagation `inotify` entre NTFS/Windows et WSL2/Docker.

---

## 3. Gouvernance Zero-Trust du dépôt GitHub par OpenTofu (`terraform/`)

Toute la politique Zero-Trust du dépôt **`blog-devsecops`** (initialisé en **Git SHA-256** : `git init --object-format=sha256`) est codifiée dans `terraform/` avec **chiffrement natif AES-GCM (PBKDF2) du state et des plans OpenTofu** :

- **`github.tf` & `variables.tf`** :
  - **Alertes et correctifs de sécurité automatiques Dependabot** activés (`enable_github_secret_scanning = false` par défaut tant que l'API GitHub renvoie `422` sur les dépôts SHA-256 en Public Preview — intégralement couvert par la porte obligatoire **Gitleaks**).
  - **Jeton `GITHUB_TOKEN` & Actions verrouillés** : `default_workflow_permissions = "read"`, `can_approve_pull_request_reviews = false`, `allowed_actions = "selected"` (`verified_allowed = false`) et **`sha_pinning_required = true`** (obligation d'épingler chaque Action par son SHA-40).
  - **Hygiène des fusions compatibles signatures GPG** : `allow_squash_merge = true` (signé par la clé GPG Web-Flow de GitHub), `allow_merge_commit = false` et `allow_rebase_merge = false`.
  - **Ruleset `verrouillage-zero-trust-main` sans aucun `bypass_actors`** (même admin), historique linéaire, signatures GPG obligatoires et **4 checks obligatoires épinglés sur `integration_id = 15368`** :
    1. `Sécurité : Scan de Secrets (Gitleaks)`
    2. `IaC : Validation OpenTofu (HCL) & TFLint`
    3. `Sécurité : Audit IaC & CI/CD (Checkov)`
    4. `Conteneur : Build, SBOM (Syft) & Scan CVE (Grype)`
  - **Ruleset `immuabilite-tags-versions`** : tags `v*` signés et immuables.

### Appliquer ou mettre à jour la configuration OpenTofu
*(Les variables `GITHUB_TOKEN` et `TF_VAR_state_passphrase` de `.env` sont déjà chargées dans ton terminal Dev Container)* :
```bash
cd terraform
tofu init
# Uniquement lors d'une réinitialisation sur un dépôt existant : tofu import github_repository.blog blog-devsecops
tofu plan
tofu apply
```

---

## 4. Portes de sécurité du pipeline CI/CD

| Étape | Outil | Sur Pull Request | Sur Push `main` / Tag `v*` | Politique d'échec |
| :--- | :--- | :---: | :---: | :--- |
| **1. Scan de secrets** | **Gitleaks** (`v3`) | Oui (`fetch-depth: 0`) | Oui | Bloquant dès détection d'un secret dans le code ou l'historique Git |
| **2. Validation HCL** | **OpenTofu `1.13.11` & TFLint** | Oui | Oui | Bloquant si formatage `tofu fmt`, schéma HCL ou règle TFLint invalide |
| **3. Scan IaC & CI** | **Checkov** (`.checkov.yaml`) | Oui | Oui | Bloquant (`soft-fail: false`) sur `Dockerfile`, `terraform/` et workflows |
| **4. Build unique & Liens** | **Buildx** (`hugo:hugo`) + **Lychee** | Oui | Oui | Archive OCI unique (Zéro-TOCTOU) + vérification des liens/ancres HTML compilés et URLs externes Markdown |
| **5. Inventaire SBOM** | **Syft** (`spdx-json`) | Oui (artefact CI) | Oui | Génère la nomenclature complète des paquets Alpine, Nginx et binaires |
| **6. Scan CVE** | **Grype** (`v7`) | Oui | Oui (+ Cron mardi 07h) | Bloquant dès sévérité **`High` / `Critical`** avec correctif (`only-fixed: true`) |
| **7. Promotion, Cosign & SLSA** | **Cosign** (`v4`) + **SLSA Provenance** | Skipped *(intentionnel)* | Oui (`@sha256:...`) | Pousse l'archive exacte sans rebuild, signe le digest, attache le SBOM SPDX et la provenance SLSA Build L3 |
