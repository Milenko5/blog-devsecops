variable "state_passphrase" {
  description = "Phrase secrète AES-GCM (PBKDF2) pour chiffrer le fichier d'état et les plans OpenTofu (via TF_VAR_state_passphrase)"
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.state_passphrase) >= 16
    error_message = "La phrase de chiffrement du state OpenTofu doit contenir au moins 16 caractères."
  }
}

variable "enable_github_secret_scanning" {
  description = "Active Secret Scanning & Push Protection natifs GitHub (désactivé par défaut car non supporté sur les dépôts Git SHA-256 en Preview ou lors d'une bascule initiale Private -> Public)"
  type        = bool
  default     = false
}
