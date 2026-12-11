#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# startdev.sh — Assistant de développement local du blog SysDev (Dev Container)
# Usage :
#   ./startdev.sh              -> Démarre Hugo Live Server (RAM + polling Obsidian)
#   ./startdev.sh --no-cache   -> Démarre sans cache (utile après édition CSS/config)
#   ./startdev.sh new <slug>   -> Crée la branche article/<slug> + le Page Bundle
#   ./startdev.sh check        -> Teste le build PROD en RAM + formatage OpenTofu
#   ./startdev.sh --help       -> Affiche l'aide
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

PORT="${HUGO_PORT:-1313}"

C_RED='\033[0;31m'
C_GREEN='\033[0;32m'
C_YELLOW='\033[1;33m'
C_CYAN='\033[0;36m'
C_BOLD='\033[1m'
C_RESET='\033[0m'

usage() {
    cat <<EOF
${C_BOLD}Usage :${C_RESET} ./startdev.sh [commande | options]

${C_BOLD}Commandes :${C_RESET}
  (aucune)           Lance le serveur Hugo en direct sur http://localhost:${PORT}
  new <slug>         Crée la branche Git 'article/<slug>' et 'content/articles/<slug>/index.md'
  check              Valide localement le build Hugo PROD (en RAM) et le formatage OpenTofu

${C_BOLD}Options du serveur :${C_RESET}
  --no-cache         Désactive FastRender et le cache Hugo (--disableFastRender --ignoreCache)
  -p, --port <port>  Change le port d'écoute (défaut : 1313)
  -h, --help         Affiche cette aide
EOF
}

require_hugo() {
    if ! command -v hugo >/dev/null 2>&1; then
        echo -e "${C_RED}[ERREUR]${C_RESET} 'hugo' est introuvable. Lance ce script depuis le terminal du Dev Container." >&2
        exit 1
    fi
}

print_status_banner() {
    local branch git_user git_sign
    branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "inconnue")"
    git_user="$(git config user.name 2>/dev/null || echo "")"
    git_sign="$(git config user.signingkey 2>/dev/null || echo "")"

    echo -e "${C_CYAN}==================================================================${C_RESET}"
    echo -e "${C_BOLD}  SysDev Blog — Environnement DEV ($(hugo version | cut -d' ' -f1-2))${C_RESET}"
    echo -e "${C_CYAN}==================================================================${C_RESET}"

    if [ "${branch}" = "main" ]; then
        echo -e "  Branche Git : ${C_YELLOW}${branch} (protégée Zero-Trust : crée une branche avant de commiter)${C_RESET}"
        echo -e "                ${C_YELLOW}Astuce : ./startdev.sh new mon-sujet${C_RESET}"
    else
        echo -e "  Branche Git : ${C_GREEN}${branch}${C_RESET}"
    fi

    if [ -n "${git_user}" ]; then
        echo -e "  Auteur Git  : ${C_GREEN}${git_user}${C_RESET} (${git_sign:+clé signature : ${git_sign}}${git_sign:-sans clé explicite})"
    else
        echo -e "  Auteur Git  : ${C_YELLOW}Non détecté (vérifie le montage ~/.gitconfig)${C_RESET}"
    fi

    echo -e "  Aperçu web  : ${C_BOLD}${C_GREEN}http://localhost:${PORT}/${C_RESET} (Ctrl+C pour arrêter)"
    echo -e "${C_CYAN}==================================================================${C_RESET}"
}

clean_stale_lock() {
    if [ -f ".hugo_build.lock" ] && ! pgrep -x "hugo" >/dev/null 2>&1; then
        rm -f ".hugo_build.lock"
    fi
}

cmd_new_article() {
    local slug="${1:-}"
    if [ -z "${slug}" ]; then
        echo -e "${C_RED}[ERREUR]${C_RESET} Précise le slug de l'article. Exemple : ./startdev.sh new cilium-ebpf-k3s" >&2
        exit 1
    fi

    # Normalisation simple (minuscules, espaces remplacés par des tirets)
    slug="$(echo "${slug}" | tr '[:upper:] ' '[:lower:]-' | tr -cd 'a-z0-9-')"
    local target_file="content/articles/${slug}/index.md"

    if [ -e "${target_file}" ]; then
        echo -e "${C_YELLOW}[INFO]${C_RESET} L'article existe déjà : ${target_file}"
    else
        local current_branch
        current_branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")"
        if [ "${current_branch}" = "main" ]; then
            echo -e "${C_CYAN}-> Création de la branche Git 'article/${slug}'...${C_RESET}"
            git switch -c "article/${slug}"
        fi
        hugo new content "articles/${slug}/index.md"
        echo -e "${C_GREEN}[OK]${C_RESET} Article créé : ${target_file}"
    fi
}

cmd_check() {
    echo -e "${C_CYAN}1/2 Test de compilation Hugo PROD (en RAM)...${C_RESET}"
    hugo --environment production --gc --minify --renderToMemory

    if command -v tofu >/dev/null 2>&1 && [ -d "terraform" ]; then
        echo -e "${C_CYAN}2/2 Vérification du formatage HCL OpenTofu (terraform/)...${C_RESET}"
        tofu fmt -check -recursive terraform
    fi

    echo -e "${C_GREEN}[OK]${C_RESET} Pré-validation locale réussie : prêt pour commit signé et Pull Request !"
}

# --- Analyse des arguments ---
EXTRA_HUGO_ARGS=()

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help|help)
            usage
            exit 0
            ;;
        new)
            require_hugo
            shift
            cmd_new_article "${1:-}"
            exit 0
            ;;
        check)
            require_hugo
            cmd_check
            exit 0
            ;;
        --no-cache|clean)
            EXTRA_HUGO_ARGS+=("--disableFastRender" "--ignoreCache")
            shift
            ;;
        -p|--port)
            PORT="${2:-1313}"
            shift 2
            ;;
        *)
            EXTRA_HUGO_ARGS+=("$1")
            shift
            ;;
    esac
done

require_hugo
clean_stale_lock

if pgrep -x "hugo" >/dev/null 2>&1; then
    echo -e "${C_YELLOW}[ATTENTION]${C_RESET} Une instance de 'hugo' tourne déjà dans le conteneur (essaie '-p 1314' ou arrête l'autre onglet)."
fi

print_status_banner

exec hugo server \
    --bind 0.0.0.0 \
    --port "${PORT}" \
    --baseURL "http://localhost:${PORT}/" \
    --navigateToChanged \
    --poll 700ms \
    --renderToMemory \
    ${EXTRA_HUGO_ARGS[@]+"${EXTRA_HUGO_ARGS[@]}"}
