# Jour 0 — Architecture DevSecOps, Gouvernance Git & Initialisation

La phase **Jour 0** définit l'architecture du blog, le verrouillage cryptographique de la chaîne logistique logicielle (*Software Supply Chain*) de Git jusqu'à **FluxCD**, l'arborescence minimaliste d'Hugo et la gouvernance Zero-Trust du dépôt GitHub par **OpenTofu**.

---

## 1. Séparation des environnements (DEV vs Pipeline CI vs Cluster FluxCD)

| Maillon | Environnement / Outil | Rôle et garanties de sécurité |
| :--- | :--- | :--- |
| **DEV (Local)** | VS Code Dev Container (`.devcontainer/`) | Rédaction Markdown sur `:1313`, gestion IaC du dépôt via **OpenTofu `1.13.2`** (`tofu` / `terraform`, vérifié par SHA-256) et commits signés GPG |
| **Contrôle d'entrée (PR)** | GitHub Ruleset + **Gitleaks**, **OpenTofu/TFLint**, **Checkov**, **Lychee**, **Syft**, **Grype** | Interdiction de push direct sur `main` (zéro `bypass_actors`), rejet des commits non signés, 4 checks obligatoires liés à l'App ID `15368` |
| **Release OCI** | GitHub Actions → **GHCR** + **Cosign** + **SLSA L3** | Promotion binaire **Zéro-TOCTOU** de l'image `nginxinc/nginx-unprivileged:1.29.8-alpine` (`UID 101`, `:8080`, CSP A+), signature Keyless OIDC + SBOM SPDX + provenance SLSA |
| **PROD (Cluster)** | Dépôt GitOps **FluxCD** externe → **Kubernetes** | Réconciliation automatique vers Kubernetes **uniquement** si la signature Cosign Keyless de l'image correspond à ce dépôt/workflow |

---

## 2. Arborescence active du dépôt

Le dépôt suit un principe de **surface minimale** : seuls les dossiers contenant réellement des fichiers versionnés sont présents (car Git ne suit pas les dossiers vides).

```text
Blog/
├── .devcontainer/                  # Environnement DEV local uniquement (VS Code Dev Containers)
│   ├── terraform/                  # Gouvernance Zero-Trust du dépôt GitHub en IaC (OpenTofu)
│   │   ├── github.tf               # Dépôt, topics SEO, permissions Actions, SHA-pinning & Rulesets
│   │   ├── providers.tf            # Provider integrations/github v6 + chiffrement d'état AES-GCM
│   │   └── variables.tf            # Phrase secrète sensible (>= 16 car.) pour le state chiffré
│   ├── Dockerfile                  # Debian Bookworm + Hugo, Go (@sha256), OpenTofu 1.13.2, Dart Sass, GPG
│   ├── devcontainer.json           # Port 1313, extensions VS Code (Hugo, TOML, FR, OpenTofu), Git GPG
│   └── devcontainer-lock.json      # Verrouillage SHA-256 officiel de la feature Dev Container (git:1)
├── .github/
│   ├── dependabot.yml              # PR hebdomadaires groupées (Blowfish, Hugo, Nginx, Go, Actions, Tofu)
│   └── workflows/
│       └── container-prod.yml      # Pipeline Zero-TOCTOU (Actions épinglées SHA-40) + scan mardi 07h
├── archetypes/
│   └── default.md                  # Modèle de front matter pour `hugo new content`
├── config/
│   ├── _default/                   # Configuration commune Blowfish v3 (français, menus, design v3)
│   ├── development/                # Surcharges DEV automatiques (`buildDrafts = true`, `buildFuture = true`)
│   └── production/                 # Surcharges PROD automatiques (`layoutSwitcher = false`, zéro brouillon)
├── content/                        # Contenus Markdown (`_index.md` Landing v3 + `posts/<slug>/index.md`)
├── deploy/
│   └── nginx/                      # Configuration serveur web du conteneur PROD (:8080)
│       ├── default.conf            # VirtualHost non-root, Gzip, cache granulaire, 404 Blowfish, /healthz
│       └── security-headers.conf   # CSP calibrée Blowfish v3, COOP, nosniff, SAMEORIGIN, Permissions-Policy
├── docs/                           # Documentation Jour 0 / Jour 1 / Jour 2 & notes (exclue de l'image PROD)
├── Dockerfile                      # Build multi-stage PROD épinglé @sha256 (hugo -> nginx-unprivileged)
├── .dockerignore                   # Exclut `.git`, `.devcontainer`, `docs/`, `.tf`, `.env*`, `public/`
├── .gitignore                      # Exclut `public/`, `resources/_gen/`, `.hugo_build.lock`, `.env*`, `.tfstate`
├── go.mod / go.sum                 # Verrouillage cryptographique du module Blowfish v3 (`v3.11.0`)
└── README.md                       # Point d'entrée du dépôt
```

### 2.1. Trace & référence des dossiers Hugo optionnels (à créer à la demande)

Lors d'un `hugo new site`, Hugo génère plusieurs dossiers vides qui ont été **volontairement nettoyés** pour éviter les dossiers fantômes non suivis par Git. Le `Dockerfile` PROD utilise un `COPY . .` filtré par `.dockerignore` : **tu peux recréer n'importe lequel des dossiers ci-dessous le jour où tu en as besoin**, sans aucune modification du `Dockerfile` ni du pipeline CI/CD :

| Dossier Hugo | Statut actuel | Quand le recréer et quoi y mettre ? |
| :--- | :--- | :--- |
| **`assets/`** | Optionnel *(absent tant que vide)* | **À créer dès que tu ajoutes un avatar, un logo ou du CSS personnalisé.** Blowfish traite ses ressources globales via *Hugo Pipes* depuis `assets/` : ex. `assets/img/avatar.jpg` (référencé par `image = "img/avatar.jpg"` dans `languages.fr.toml`), `assets/img/logo.png`, ou `assets/css/custom.css` pour surcharger le style CSS du thème. *(Note : les images propres à un article vont directement dans le dossier Page Bundle de l'article sous `content/posts/<article>/`, pas dans `assets/`).* |
| **`static/`** | Optionnel *(absent tant que vide)* | **À créer pour servir des fichiers bruts copiés tels quels à la racine `/` du site**, sans transformation par Hugo Pipes : favicons personnalisés (`static/favicon-32x32.png`, `static/apple-touch-icon.png`), fichier `static/.well-known/security.txt`, clé GPG publique téléchargeable, etc. |
| **`layouts/`** | Optionnel *(absent tant que vide)* | **À créer uniquement si tu veux surcharger un template HTML de Blowfish v3** sans modifier le thème : ex. `layouts/partials/extend-head.html` ou `layouts/partials/extend-footer.html` (points d'extension natifs prévus par Blowfish), ou un shortcode maison dans `layouts/shortcodes/mon-shortcode.html`. |
| **`i18n/`** | Optionnel *(absent tant que vide)* | **À créer uniquement pour personnaliser un libellé d'interface français** de Blowfish v3 via un fichier `i18n/fr.yaml`. |
| **`data/`** | Optionnel *(absent tant que vide)* | **À créer uniquement si tu alimentes des templates/shortcodes personnalisés avec des fichiers de données** structurées (`.yaml`, `.json`, `.toml`). |
| **`themes/`** | **Obsolète / à ne pas recréer** | Inutile et ignoré (`.dockerignore`) : le thème Blowfish v3 est intégralement géré par **Hugo Modules** (`config/_default/module.toml` + `go.mod` / `go.sum`). |

---

## 3. Gouvernance Zero-Trust du dépôt GitHub par OpenTofu (`.devcontainer/terraform/`)

Toute la politique Zero-Trust du dépôt (`blog-devsecops`) est codifiée dans `.devcontainer/terraform/` avec **chiffrement natif AES-GCM (PBKDF2) du state et des plans OpenTofu** :

- **`github.tf`** :
  - **Secret Scanning & Push Protection** activés au niveau du dépôt, alertes et correctifs de sécurité automatiques Dependabot activés.
  - **Jeton `GITHUB_TOKEN` & Actions verrouillés** : `default_workflow_permissions = "read"`, `can_approve_pull_request_reviews = false`, `allowed_actions = "selected"` (liste blanche explicite des 13 Actions tierces utilisées, `verified_allowed = false`) et **`sha_pinning_required = true`** (obligation plateforme d'épingler chaque Action par son SHA-40 de commit).
  - **Hygiène des fusions compatibles signatures GPG** : `allow_squash_merge = true` (signé automatiquement par la clé GPG Web-Flow de GitHub), `allow_merge_commit = false` et `allow_rebase_merge = false` (évite l'échec des rebases UI non signables).
  - **Ruleset `verrouillage-zero-trust-main` sans aucun `bypass_actors`** (même l'administrateur doit passer par une PR signée + CI verte), historique linéaire, signatures GPG obligatoires et **4 checks obligatoires épinglés sur `integration_id = 15368` (anti-spoofing GitHub Actions)** :
    1. `Sécurité : Scan de Secrets (Gitleaks)`
    2. `IaC : Validation OpenTofu (HCL) & TFLint`
    3. `Sécurité : Audit IaC & CI/CD (Checkov)`
    4. `Conteneur : Build, SBOM (Syft) & Scan CVE (Grype)`
  - **Ruleset `immuabilite-tags-versions`** : tags `v*` signés, non supprimables et non modifiables.

### Appliquer la configuration OpenTofu depuis le Dev Container
```bash
cd .devcontainer/terraform
export GITHUB_TOKEN="ghp_..." # ou Fine-Grained PAT (Administration: Read/Write sur le dépôt)
export TF_VAR_state_passphrase="<ta-phrase-secrete-d-au-moins-16-caracteres>"

tofu init
tofu plan
tofu apply
```

> **Pourquoi `pull_request` n'a pas de `paths-ignore` dans le workflow ?** Sur une branche protégée par des *Required Status Checks*, si un filtre `paths-ignore` empêchait le workflow de tourner sur une PR modifiant uniquement `docs/` ou `.devcontainer/`, GitHub bloquerait indéfiniment la fusion en attendant le rapport des 4 checks requis. Le workflow valide donc **100 % des PR**, tandis que `push` sur `main` ignore `docs/` et `.devcontainer/` pour ne pas republier inutilement une image identique sur GHCR.

---

## 4. Portes de sécurité du pipeline CI/CD

| Étape | Outil | Sur Pull Request | Sur Push `main` / Tag `v*` | Politique d'échec |
| :--- | :--- | :---: | :---: | :--- |
| **1. Scan de secrets** | **Gitleaks** (`v3`) | Oui (`fetch-depth: 0`) | Oui | Bloquant dès détection d'un secret dans le code ou l'historique Git |
| **2. Validation HCL** | **OpenTofu `1.13.2` & TFLint** | Oui | Oui | Bloquant si formatage `tofu fmt`, schéma HCL ou règle TFLint invalide |
| **3. Scan IaC & CI** | **Checkov** (`v12`) | Oui | Oui | Bloquant (`soft_fail: false`) sur `Dockerfile`, `.devcontainer/terraform/` et workflows |
| **4. Build unique & Liens** | **Buildx** + `hugo mod verify` + **Lychee** | Oui | Oui | Archive OCI unique (Zéro-TOCTOU) + échec si lien interne/ancre/image HTML ou lien externe Markdown cassé |
| **5. Inventaire SBOM** | **Syft** (`spdx-json`) | Oui (artefact CI) | Oui | Génère la liste exhaustive des paquets Alpine, Nginx et binaires sur l'archive exacte |
| **6. Scan CVE** | **Grype** (`v7`) | Oui | Oui (+ Cron mardi 07h) | Bloquant dès sévérité **`High` / `Critical`** avec correctif (`only-fixed: true`) |
| **7. Promotion, Cosign & SLSA** | **Cosign** (`v4`) + **SLSA Provenance** | Non (aucun push) | Oui (`@sha256:...`) | Pousse l'archive exacte sans rebuild, signe le digest, attache le SBOM SPDX et la provenance SLSA Build L3 |
