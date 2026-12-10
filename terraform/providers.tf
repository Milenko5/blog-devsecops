terraform {
  required_version = ">= 1.13.2"

  required_providers {
    github = {
      source  = "integrations/github"
      version = "~> 6.0"
    }
  }

  # Fonctionnalité exclusive à OpenTofu : Chiffrement natif du State (DevSecOps)
  encryption {
    key_provider "pbkdf2" "homelab_key" {
      passphrase = var.state_passphrase
    }
    method "aes_gcm" "methode_aes_gcm" {
      keys = key_provider.pbkdf2.homelab_key
    }
    state {
      method   = method.aes_gcm.methode_aes_gcm
      enforced = true
    }
    plan {
      method   = method.aes_gcm.methode_aes_gcm
      enforced = true
    }
  }
}

# Authentification automatique via la variable d'environnement GITHUB_TOKEN (.env)
provider "github" {}
