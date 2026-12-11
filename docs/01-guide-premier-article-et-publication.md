# Guide : Rédiger un article (WSL / Obsidian), ouvrir une PR signée et déployer via FluxCD (Jour 1)

La branche `main` étant verrouillée en **Zero-Trust** (aucun push direct, aucun `bypass_actors`, commits signés obligatoires et 4 portes CI bloquantes), tout nouvel article ou ajustement passe par une **branche dédiée et une Pull Request**. Le déploiement Kubernetes est ensuite assuré par ton dépôt GitOps **FluxCD** après vérification de la signature **Cosign Keyless**.

---

## Partie A — Rédiger un article en local (WSL + Dev Container + Obsidian)

### 1. Ouvrir le Dev Container depuis WSL
Depuis ton terminal **WSL**, place-toi dans le dossier du projet et lance VS Code afin que le Dev Container hérite automatiquement de ton `~/.gitconfig`, ton `~/.ssh` et ton `gpg-agent` WSL :

```bash
cd "/mnt/c/Users/icpvs/OneDrive/Documents/Obsidian Vault/test/1_Projets/Blog"
code .
# Puis dans VS Code : "Reopen in Container"
```

### 2. Créer la branche, le Page Bundle et démarrer l'aperçu Chrome
Dans le terminal intégré du Dev Container, remets `main` à jour puis utilise l'assistant **`./startdev.sh`** :

```bash
git switch main && git pull

# Crée automatiquement la branche 'article/mon-nouvel-article' + 'content/articles/mon-nouvel-article/index.md'
./startdev.sh new mon-nouvel-article

# Démarre Hugo en RAM avec --poll 700ms et --baseURL http://localhost:1313/
./startdev.sh
```

Ouvre ensuite **Chrome** sur Windows à l'adresse **http://localhost:1313**.
*(Grâce à `config/development/hugo.toml`, les brouillons `draft: true` sont automatiquement visibles en local. Si tu modifies `sysdev.css` ou `params.toml`, relance avec `./startdev.sh --no-cache`).*

### 3. Rédiger et illustrer l'article (Page Bundle)

Structure du dossier créé par `./startdev.sh new mon-nouvel-article` :

```text
content/articles/mon-nouvel-article/
├── index.md          # Contenu Markdown de l'article
├── feature.webp      # (Optionnel) Image principale / miniature de carte
└── architecture.png  # (Optionnel) Schéma inséré avec ![Architecture](architecture.png)
```

#### Conseils pour une image `feature.*` nette et entière
- **Dimensions idéales :** **`1200 × 800` px** (ratio `3:2` natif des cartes Blowfish) ou **`1200 × 675` px** (`16:9`, idéal pour l'aperçu de partage LinkedIn), poids `< 500 Ko`.
- **Format recommandé :** **`.webp`** ou **`.png`** pour les schémas techniques contenant du texte ; **`.webp`** ou **`.jpg`** pour les illustrations/photos.
- **Éviter le rognage et le fondu sur le titre :** si tu veux afficher l'image `feature.*` en entier avec un titre parfaitement lisible hors de l'image (plutôt qu'en fond recadré `background`), ajoute `heroStyle: "big"` dans le front matter de l'article (ou globalement sous `[article]` dans `config/_default/params.toml`).

Lorsque ton article est terminé et relu sur `http://localhost:1313` :
1. Passe **`draft: false`** dans le front matter de `index.md`.
2. Lance la pré-validation locale (compile Hugo `production` en RAM + vérifie le formatage OpenTofu) :
   ```bash
   ./startdev.sh check
   ```

---

## Partie B — Pull Request signée, Portes Zero-Trust & Publication

### 4. Commiter (signé automatiquement) et ouvrir la Pull Request

```bash
git add content/articles/mon-nouvel-article/
git commit -S -m "feat(article): ajout de l'article mon-nouvel-article"
git push -u origin article/mon-nouvel-article
```

Ouvre la **Pull Request** vers `main` sur GitHub :
1. GitHub vérifie le badge **`Verified`** sur tes commits.
2. Les **4 portes Zero-Trust obligatoires** s'exécutent (liées à l'App ID `15368` de GitHub Actions) :
   - **`Sécurité : Scan de Secrets (Gitleaks)`**
   - **`IaC : Validation OpenTofu (HCL) & TFLint`**
   - **`Sécurité : Audit IaC & CI/CD (Checkov)`**
   - **`Conteneur : Build, SBOM (Syft) & Scan CVE (Grype)`** *(inclut aussi la validation des liens internes/externes avec **Lychee**)*
   *(Sur une PR, le 5e job `Publication` apparaît en **Skipped** : c'est normal, aucune branche non fusionnée n'a le droit de publier ni signer une image de production).*
3. Une fois les 4 checks au vert, clique sur **Squash and merge** (signé automatiquement par la clé Web-Flow de GitHub).

### 5. Promotion automatique sur GHCR après fusion (Zéro-TOCTOU)
La fusion sur `main` déclenche un événement `push` où le 5e job **`Publication : Push GHCR, Cosign Keyless & SLSA Provenance`** s'exécute sur l'archive binaire exacte vérifiée :
1. Pousse l'image sur `ghcr.io/milenko5/blog-devsecops` avec les tags :
   - **`main-YYYYMMDDHHmmss-<sha>`** *(triable chronologiquement pour `ImagePolicy` de FluxCD)*,
   - **`sha-<sha>`**, **`vX.Y.Z`** *(si tag SemVer)* et **`latest`**.
2. Signe le **digest immuable** (`@sha256:...`) via **Cosign Keyless (OIDC Sigstore)**.
3. Attache l'**attestation SBOM SPDX signée** (`cosign attest --type spdxjson`) et la **provenance SLSA Build Level 3** (`actions/attest-build-provenance`).

*(Pense à définir la variable `SITE_BASE_URL = https://blog.ton-domaine.com/` dans `Settings → Secrets and variables → Actions → Variables`).*

---

## Partie C — Paramètres de raccordement pour ton projet GitOps FluxCD

### 1. Coordonnées runtime du conteneur PROD
- **Image OCI :** `ghcr.io/milenko5/blog-devsecops`
- **Port HTTP non-root :** `8080` (`UID 101`, sonde `GET /healthz`, en-têtes CSP & cache gérés par Nginx)
- **Contexte Pod Security `restricted` :** `runAsNonRoot: true`, `runAsUser: 101`, `runAsGroup: 101`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, volume `emptyDir` monté sur `/tmp`.

### 2. Règle de tri automatique des tags pour FluxCD (`ImagePolicy`)
```yaml
filterTags:
  pattern: '^main-(?P<ts>[0-9]{14})-[a-f0-9]+$'
  extract: '$ts'
policy:
  numerical:
    order: asc
```

### 3. Identité Cosign Keyless à exiger côté cluster
- **OIDC Issuer :** `https://token.actions.githubusercontent.com`
- **Certificate Identity Regexp :**
  ```text
  ^https://github\.com/Milenko5/blog-devsecops/\.github/workflows/container-prod\.yml@refs/(heads/main|tags/v.*)$
  ```
