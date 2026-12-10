#!/usr/bin/env bash
set -eu

CACHE_DIR="${HOME}/.cache/blog-devcontainer-git"
mkdir -p "${CACHE_DIR}/ssh"

# Si un précédent bind-mount Docker a créé un dossier vide ~/.gitconfig par erreur, le nettoyer
if [ -d "${HOME}/.gitconfig" ]; then
    rmdir "${HOME}/.gitconfig" 2>/dev/null || true
fi

# 1. Réveiller gpg-agent côté WSL pour le transfert automatique du socket GPG par VS Code
gpgconf --launch gpg-agent 2>/dev/null || true

# 2. Détecter le vrai fichier .gitconfig (WSL ~/.gitconfig -> WSL XDG -> Windows /mnt/c/Users/*/.gitconfig)
rm -f "${CACHE_DIR}/gitconfig"
for candidate in \
    "${HOME}/.gitconfig" \
    "${XDG_CONFIG_HOME:-${HOME}/.config}/git/config" \
    "/mnt/c/Users/icpvs/.gitconfig" \
    /mnt/c/Users/*/.gitconfig; do
    if [ -f "${candidate}" ] && [ -s "${candidate}" ]; then
        cp -f "${candidate}" "${CACHE_DIR}/gitconfig"
        break
    fi
done
touch "${CACHE_DIR}/gitconfig"

# 3. Détecter les clés SSH (WSL ~/.ssh prioritaire, sinon fallback Windows /mnt/c/Users/icpvs/.ssh)
rm -rf "${CACHE_DIR}/ssh"
mkdir -p "${CACHE_DIR}/ssh"
if [ -d "${HOME}/.ssh" ] && [ -n "$(ls -A "${HOME}/.ssh" 2>/dev/null || true)" ]; then
    cp -rf "${HOME}/.ssh/." "${CACHE_DIR}/ssh/" 2>/dev/null || true
elif [ -d "/mnt/c/Users/icpvs/.ssh" ]; then
    cp -rf "/mnt/c/Users/icpvs/.ssh/." "${CACHE_DIR}/ssh/" 2>/dev/null || true
fi
