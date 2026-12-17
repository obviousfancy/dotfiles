#!/bin/bash
# =============================================================================
# get.sh — Instalador de una línea
#
#   curl -fsSL https://raw.githubusercontent.com/Obviousfancy/dotfiles/main/get.sh | bash
#
# Clona (o actualiza) el repo y crea el comando "dotfiles".
# Variables opcionales: DOTFILES_DIR (destino) y DOTFILES_REPO (otro fork).
# =============================================================================
set -euo pipefail

REPO="${DOTFILES_REPO:-https://github.com/Obviousfancy/dotfiles.git}"
DEST="${DOTFILES_DIR:-$HOME/.dotfiles}"

if [ "$EUID" -eq 0 ]; then
    echo "No lo ejecutes como root: pide sudo solo cuando lo necesita." >&2
    exit 1
fi

if ! command -v git &>/dev/null; then
    echo "→ Instalando git..."
    if   command -v apt-get &>/dev/null; then sudo apt-get update -qq && sudo apt-get install -y git
    elif command -v dnf     &>/dev/null; then sudo dnf install -y git
    elif command -v pacman  &>/dev/null; then sudo pacman -S --noconfirm git
    else echo "Instala git y vuelve a ejecutar." >&2; exit 1
    fi
fi

if [ -d "$DEST/.git" ]; then
    echo "→ Ya existe $DEST, actualizando..."
    git -C "$DEST" pull --ff-only
else
    echo "→ Clonando en $DEST..."
    git clone --depth 1 "$REPO" "$DEST"
fi

bash "$DEST/install.sh" link

echo ""
echo "Listo. Abre el menú con:  dotfiles"
echo "Revisar novedades:        dotfiles check"
