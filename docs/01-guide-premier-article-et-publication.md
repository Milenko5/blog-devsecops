# Guide : Écrire via Pull Request signée et déployer via FluxCD + Cosign (Jour 1)

La branche `main` étant verrouillée en **Zero-Trust** (aucun push direct, aucun `bypass_actors`, commits signés obligatoires et 4 portes CI bloquantes), toute création ou modification d'article passe par une **branche dédiée et une Pull Request**. Le déploiement Kubernetes est ensuite assuré par ton dépôt GitOps **FluxCD** après vérification de la signature **Cosign Keyless**.

---

## Partie A — Rédiger un article en local (Dev Container)

### 1. Vérifier que ta signature GPG fonctionne (une seule fois)
Ton `.devcontainer/devcontainer.json` active déjà `commit.gpgsign = true`. Vérifie dans le terminal du Dev Container que ta clé secrète est présente et que la clé publique correspondante est ajoutée dans **GitHub → Settings → SSH and GPG keys** :

```bash
gpg --list-secret-keys --keyid-format=long
git config --global user.signingkey <ID_DE_TA_CLE_GPG>
```

### 2. Créer une branche de travail et lancer l'aperçu
Toujours partir d'une branche `main` à jour :

```bash
git switch main && git pull
git switch -c post/mon-nouvel-article

# Lancer le serveur local Hugo en RAM (brouillons activés automatiquement via config/development/)
hugo server --bind 0.0.0.0 --navigateToChanged
```

### 3. Créer et rédiger l'article (Page Bundle)

```bash
hugo new content posts/mon-nouvel-article/index.md
```

Structure du dossier de l'article :

```text
content/posts/mon-nouvel-article/
├── index.md          # Contenu Markdown de l'article
├── featured.jpg      # (Optionnel) Miniature de carte + bannière Hero en fondu (fade)
└── pipeline.png      # (Optionnel) Schéma inséré avec ![Pipeline](pipeline.png)
```

> **Et si tu veux ajouter une photo de profil auteur ou un favicon global ?**
> - Pour un **avatar / logo traité par Blowfish** : crée le dossier `assets/img/` à la racine du dépôt, dépose `assets/img/avatar.jpg` et référence `image = "img/avatar.jpg"` sous `[params.author]` dans `config/_default/languages.fr.toml`.
> - Pour des **favicons ou un `security.txt`** : crée le dossier `static/` à la racine (ex. `static/favicon-32x32.png`). Le `Dockerfile` PROD détectera et embarquera ces dossiers automatiquement dès qu'ils contiennent un fichier *(voir la référence complète des dossiers Hugo dans `docs/00-jour-0-initialisation.md` § 2.1)*.

Lorsque ton article est terminé et relu sur `http://localhost:1313` :
1. Passe **`draft: false`** dans le front matter de `index.md`.
2. *(Optionnel)* Vérifie localement que la compilation `production` s'exécute sans erreur (pense à supprimer le dossier `public/` généré si tu lances `hugo` sans `--renderToMemory`, ou utilise directement `--renderToMemory`) :
   ```bash
   hugo --environment production --gc --minify --renderToMemory
   ```

---

## Partie B — Pull Request, Scans de sécurité & Publication signée

### 4. Commiter (signé) et ouvrir la Pull Request

```bash
git add content/posts/mon-nouvel-article/
git commit -S -m "feat(post): ajout de l'article mon-nouvel-article"
git push -u origin post/mon-nouvel-article
```

Ouvre ensuite la **Pull Request** vers `main` sur GitHub :
1. GitHub vérifie le badge **`Verified`** sur tes commits.
2. Les **4 portes Zero-Trust obligatoires** s'exécutent (liées à l'App ID `15368` de GitHub Actions) :
   - **`Sécurité : Scan de Secrets (Gitleaks)`** : vérifie l'absence de tout secret dans l'historique Git,
   - **`IaC : Validation OpenTofu (HCL) & TFLint`** : valide le code `.devcontainer/terraform/`,
   - **`Sécurité : Audit IaC & CI/CD (Checkov)`** : audite le `Dockerfile`, OpenTofu et les workflows,
   - **`Conteneur : Build, SBOM (Syft) & Scan CVE (Grype)`** : compile l'archive binaire unique de l'image PROD, vérifie tous les liens internes/externes et images avec **Lychee**, génère le SBOM SPDX avec **Syft** et bloque toute CVE `High`/`Critical` corrigible avec **Grype**.
3. Une fois les 4 checks au vert, clique sur **Squash and merge** (GitHub signe automatiquement le commit de fusion sur `main`).

### 5. Ce qui est promu automatiquement sur GHCR après le merge (Zéro-TOCTOU)
Après la fusion sur `main`, le job **`Publication : Push GHCR, Cosign Keyless & SLSA Provenance`** récupère **l'archive binaire exacte** validée à l'étape précédente (sans aucune recompilation) et :
1. Pousse l'image sur `ghcr.io/<ton-pseudo>/<ton-depot>` avec les tags :
   - **`main-YYYYMMDDHHmmss-<sha7>`** : tag horodaté triable chronologiquement (conçu pour `ImagePolicy` de **FluxCD**),
   - **`sha-<sha7>`** : tag lié au commit Git,
   - **`vX.Y.Z`** / **`X.Y`** : si tu pousses un tag Git SemVer signé (`v1.0.0`),
   - **`latest`**.
2. Signe le **digest immuable** (`ghcr.io/<ton-pseudo>/<ton-depot>@sha256:...`) en mode **Cosign Keyless (OIDC Sigstore)**.
3. Attache une **attestation SBOM SPDX signée** (`cosign attest --type spdxjson`) sur ce digest.
4. Attache une **attestation de provenance SLSA Build Level 3** (`actions/attest-build-provenance`) sur ce digest.

*(Pense à configurer la variable GitHub Actions `SITE_BASE_URL = https://blog.ton-domaine.com/` dans `Settings → Secrets and variables → Actions → Variables` de ce dépôt.)*

---

## Partie C — Paramètres de raccordement pour ton projet GitOps FluxCD

Voici les informations exactes produites par ce dépôt à renseigner dans ton dépôt **FluxCD** existant :

### 1. Coordonnées de l'image & du conteneur runtime
- **Registre OCI :** `ghcr.io/<ton-pseudo>/<ton-depot>` (tout en minuscules)
- **Port du conteneur :** `8080` (HTTP non-root, en-têtes CSP & cache déjà gérés par Nginx)
- **Sonde `livenessProbe` / `readinessProbe` :** `GET /healthz` sur le port `8080`
- **Contexte de sécurité Pod Security `restricted` :** `runAsNonRoot: true`, `runAsUser: 101`, `runAsGroup: 101`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, avec un volume `emptyDir` monté sur `/tmp`.

### 2. Règle de tri automatique des tags pour FluxCD (`ImageRepository` + `ImagePolicy`)
Pour déployer automatiquement chaque fusion sur `main` via Flux Image Automation :
```yaml
filterTags:
  pattern: '^main-(?P<ts>[0-9]{14})-[a-f0-9]+$'
  extract: '$ts'
policy:
  numerical:
    order: asc
```
*(Ou `semver.range: ">=1.0.0"` si tu préfères déclencher les mises en ligne par tags Git signés `v1.x.y`.)*

### 3. Identité cryptographique Cosign Keyless à exiger côté cluster
Pour que FluxCD / ton contrôleur d'admission Kubernetes (Kyverno / Sigstore Policy Controller / `OCIRepository.spec.verify`) **bloque toute image non signée par ce pipeline précis**, configure la vérification Keyless avec :

- **OIDC Issuer (`certificateOidcIssuer` / `issuer`) :**
  ```text
  https://token.actions.githubusercontent.com
  ```
- **Certificate Identity Regexp (`certificateIdentityRegexp` / `subject`) :**
  ```text
  ^https://github\.com/<ton-pseudo>/<ton-depot>/\.github/workflows/container-prod\.yml@refs/(heads/main|tags/v.*)$
  ```
