# -----------------------------------------------------------------------------
# 1. Dépôt GitHub Zero-Trust (Blog SysAdmin & DevSecOps)
# -----------------------------------------------------------------------------
resource "github_repository" "blog" {
  # checkov:skip=CKV_GIT_1:Vitrine publique Blog SysAdmin et DevSecOps
  # checkov:skip=CKV_GIT_3:Alertes gerees via la ressource dediee v6 github_repository_vulnerability_alerts
  # checkov:skip=CKV2_GIT_1:Protection de branche geree via github_repository_ruleset Zero-Trust
  name        = "blog-devsecops"
  description = "Blog technique SysAdmin & DevSecOps (Hugo, Blowfish v3, Nginx non-root, OpenTofu, Cosign Keyless, Syft/Grype, Checkov, GitOps FluxCD)"
  visibility  = "public"

  has_issues      = true
  has_discussions = false
  has_projects    = false
  has_wiki        = false

  auto_init = false

  # Hygiène Git Zero-Trust : historique linéaire signé, Squash signé par GitHub Web-Flow, aucun rebase UI non signé
  allow_merge_commit          = false
  allow_squash_merge          = true
  allow_rebase_merge          = false
  allow_auto_merge            = false
  allow_update_branch         = true
  delete_branch_on_merge      = true
  web_commit_signoff_required = true

  squash_merge_commit_title   = "PR_TITLE"
  squash_merge_commit_message = "PR_BODY"

  # Désactivé par défaut sur les dépôts Git SHA-256 (Public Preview GitHub renvoie HTTP 422
  # sur Secret Scanning natif — compensé par la porte CI obligatoire Gitleaks)
  dynamic "security_and_analysis" {
    for_each = var.enable_github_secret_scanning ? [1] : []
    content {
      secret_scanning {
        status = "enabled"
      }
      secret_scanning_push_protection {
        status = "enabled"
      }
    }
  }
}

# 1.a Étiquettes SEO du dépôt (Ressource dédiée v6+ remplaçant l'attribut déprécié : topics)
resource "github_repository_topics" "blog_topics" {
  repository = github_repository.blog.name

  topics = [
    "devsecops",
    "kubernetes",
    "k3s",
    "opentofu",
    "terraform",
    "ansible",
    "fluxcd",
    "gitops",
    "cilium",
    "ebpf",
    "incus",
    "zero-trust",
    "hugo",
    "blowfish",
    "cosign"
  ]
}

# 1.b Alertes de vulnérabilités et correctifs de sécurité automatiques Dependabot
resource "github_repository_vulnerability_alerts" "blog_alerts" {
  repository = github_repository.blog.name
}

resource "github_repository_dependabot_security_updates" "blog_security_updates" {
  repository = github_repository.blog.name
  enabled    = true
  depends_on = [github_repository_vulnerability_alerts.blog_alerts]
}

# 1.c Permissions Zero-Trust de GitHub Actions (Moindre privilège 'read' + interdiction d'auto-approuver des PR)
resource "github_workflow_repository_permissions" "blog_actions_permissions" {
  repository                       = github_repository.blog.name
  default_workflow_permissions     = "read"
  can_approve_pull_request_reviews = false
}

# 1.d Liste blanche Zero-Trust des GitHub Actions & obligation d'épinglage par SHA-40 complet
resource "github_actions_repository_permissions" "blog_allowed_actions" {
  repository           = github_repository.blog.name
  allowed_actions      = "selected"
  sha_pinning_required = true

  allowed_actions_config {
    github_owned_allowed = true
    verified_allowed     = false

    patterns_allowed = [
      "anchore/sbom-action@*",
      "anchore/scan-action@*",
      "bridgecrewio/checkov-action@*",
      "docker/build-push-action@*",
      "docker/login-action@*",
      "docker/metadata-action@*",
      "docker/setup-buildx-action@*",
      "docker/setup-qemu-action@*",
      "gitleaks/gitleaks-action@*",
      "lycheeverse/lychee-action@*",
      "opentofu/setup-opentofu@*",
      "sigstore/cosign-installer@*",
      "terraform-linters/setup-tflint@*"
    ]
  }
}

# -----------------------------------------------------------------------------
# 2. Ruleset : Verrouillage Zero-Trust de la branche principale (main)
#    Aucun bypass_actors : Même l'admin doit passer par une PR signée GPG + CI verte
# -----------------------------------------------------------------------------
resource "github_repository_ruleset" "protection_branche_main" {
  name        = "verrouillage-zero-trust-main"
  repository  = github_repository.blog.name
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  rules {
    deletion                = true
    non_fast_forward        = true
    required_linear_history = true
    required_signatures     = true

    pull_request {
      required_approving_review_count   = 0
      dismiss_stale_reviews_on_push     = true
      require_code_owner_review         = false
      require_last_push_approval        = false
      required_review_thread_resolution = true
    }

    # Anti-spoofing Zero-Trust : integration_id = 15368 impose que seul GitHub Actions émette ces checks
    required_status_checks {
      strict_required_status_checks_policy = true

      required_check {
        context        = "Sécurité : Scan de Secrets (Gitleaks)"
        integration_id = 15368
      }
      required_check {
        context        = "IaC : Validation OpenTofu (HCL) & TFLint"
        integration_id = 15368
      }
      required_check {
        context        = "Sécurité : Audit IaC & CI/CD (Checkov)"
        integration_id = 15368
      }
      required_check {
        context        = "Conteneur : Build, SBOM (Syft) & Scan CVE (Grype)"
        integration_id = 15368
      }
    }
  }
}

# -----------------------------------------------------------------------------
# 3. Ruleset : Protection et immuabilité des tags de release (v*)
# -----------------------------------------------------------------------------
resource "github_repository_ruleset" "protection_tags_versions" {
  name        = "immuabilite-tags-versions"
  repository  = github_repository.blog.name
  target      = "tag"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["refs/tags/v*"]
      exclude = []
    }
  }

  rules {
    deletion            = true
    non_fast_forward    = true
    update              = true
    required_signatures = true
  }
}
