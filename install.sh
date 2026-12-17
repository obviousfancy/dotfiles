#!/bin/bash
# =============================================================================
# install.sh — Orquestador principal del entorno de desarrollo
# Autor: Obviousfancy
# Repo:  https://github.com/Obviousfancy/dotfiles
# =============================================================================

#set -e

# readlink -f: funciona también cuando se ejecuta como el comando "dotfiles" (enlace)
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
mkdir -p "$SCRIPT_DIR/logs"

chmod +x "$SCRIPT_DIR/scripts/"*.sh

# Cargar preflight (que a su vez carga detect-os)
source "$SCRIPT_DIR/scripts/preflight.sh"

# Colores ya disponibles via detect-os
menu() {
  local ran=0
  while true; do
    clear
    echo -e "${BOLD}${BLUE}"
    echo "  ╔══════════════════════════════════════════════════╗"
    echo "  ║         Dotfiles — Entorno Embedded Linux        ║"
    echo "  ║                 by Obviousfancy                  ║"
    echo "  ╚══════════════════════════════════════════════════╝"
    echo -e "${NC}"
    print_os_info

    echo -e "  Selecciona qué instalar:\n"
    echo -e "  ${GREEN}1)${NC} 🔧 Hardware Tools   (KiCad, FreeCAD, SolidCraft, Arduino, LaTeX, Vivado)"
    echo -e "  ${GREEN}2)${NC} 💻 Dev Tools         (VS Code, Docker, Git, JetBrains)"
    echo -e "  ${GREEN}3)${NC} 🔬 Embedded Tools    (ARM GCC, STM32CubeIDE, OpenOCD)"
    echo -e "  ${GREEN}4)${NC} 📦 SDKs              (picotool, Pico SDK, ESP-IDF, PlatformIO)"
    echo -e "  ${GREEN}a)${NC} 🚀 Todo              (instalación completa)"
    echo -e "  ${GREEN}u)${NC} 🔄 Actualizar        (solo lo ya instalado)"
    echo -e "  ${RED}q)${NC} Salir\n"
    read -rp "  Selección: " choice || break

    case $choice in
        1) bash "$SCRIPT_DIR/scripts/hardware-tools.sh" ;;
        2) bash "$SCRIPT_DIR/scripts/dev-tools.sh" ;;
        3) bash "$SCRIPT_DIR/scripts/embedded-tools.sh" ;;
        4) bash "$SCRIPT_DIR/scripts/sdk-tools.sh" ;;
        u)
            bash "$SCRIPT_DIR/scripts/update-tools.sh" --menu
            continue
            ;;
        a)
            bash "$SCRIPT_DIR/scripts/hardware-tools.sh" --all
            bash "$SCRIPT_DIR/scripts/dev-tools.sh" --all
            bash "$SCRIPT_DIR/scripts/embedded-tools.sh" --all
            bash "$SCRIPT_DIR/scripts/sdk-tools.sh" --all
            ;;
        q) echo "  Saliendo."; break ;;
        *) error "Opción no válida"; sleep 1; continue ;;
    esac
    ran=1
  done
  [ "$ran" -eq 1 ]
}

usage() {
    cat << HELP
Uso: dotfiles [comando]

  (sin comando)   menú interactivo
  check [nombre]  ver qué hay de nuevo, sin instalar nada
  update [nombre] actualizar lo ya instalado (todo, o solo una herramienta)
  self-update     actualizar los propios dotfiles (git pull)
  hw | dev | emb | sdk   abrir el menú de una sección
  all             instalar todo
  link            crear el comando "dotfiles" en /usr/local/bin
HELP
}

# Descarga los commits nuevos del repo. Termina con exit: el script que se
# está ejecutando acaba de cambiar en disco y bash no debe seguir leyéndolo
self_update() {
    local N
    git -C "$SCRIPT_DIR" rev-parse --git-dir &>/dev/null \
        || { error "$SCRIPT_DIR no es un repositorio git"; exit 1; }
    log "Buscando cambios en el repo..."
    git -C "$SCRIPT_DIR" fetch --quiet || { error "No se pudo consultar el remoto"; exit 1; }
    N=$(git -C "$SCRIPT_DIR" rev-list --count 'HEAD..@{u}')
    if [ "$N" -eq 0 ]; then
        success "Ya tienes la última versión ($(git -C "$SCRIPT_DIR" rev-parse --short HEAD))"
        exit 0
    fi
    echo ""
    git -C "$SCRIPT_DIR" log --oneline 'HEAD..@{u}'
    echo ""
    if git -C "$SCRIPT_DIR" pull --ff-only --quiet; then
        success "Dotfiles actualizado ($N commits)"
        exit 0
    fi
    error "No se pudo actualizar: tienes cambios locales o el historial divergió"
    warn "Revisa: git -C $SCRIPT_DIR status"
    exit 1
}

# Acepta "dotfiles update freecad" y "./install.sh --update freecad"
case "${1:-}" in
    check|update|link|all|hw|dev|emb|sdk|help|self-update) set -- "--$1" "${@:2}" ;;
esac

case "${1:-}" in
    --help|-h) usage ;;
    --link)
        sudo ln -sfn "$SCRIPT_DIR/install.sh" /usr/local/bin/dotfiles &&
            success "Listo: ahora puedes usar 'dotfiles check' y 'dotfiles update'"
        ;;
    --check) bash "$SCRIPT_DIR/scripts/check-updates.sh" "${@:2}" ;;
    --self-update) self_update ;;
    --all)
        preflight_check
        bash "$SCRIPT_DIR/scripts/hardware-tools.sh" --all
        bash "$SCRIPT_DIR/scripts/dev-tools.sh" --all
        bash "$SCRIPT_DIR/scripts/embedded-tools.sh" --all
        bash "$SCRIPT_DIR/scripts/sdk-tools.sh" --all
        
        post_install    # ← agregar aquí
        ;;
    --hw)  bash "$SCRIPT_DIR/scripts/hardware-tools.sh" ;;
    --dev) bash "$SCRIPT_DIR/scripts/dev-tools.sh" ;;
    --emb) bash "$SCRIPT_DIR/scripts/embedded-tools.sh" ;;
    --sdk) bash "$SCRIPT_DIR/scripts/sdk-tools.sh" ;;
    --update) bash "$SCRIPT_DIR/scripts/update-tools.sh" "${@:2}" ;;
    *)
        preflight_check  # Solo aparece en el flujo interactivo normal
        menu && post_install    # solo si se entró a alguna sección

        ;;
esac
