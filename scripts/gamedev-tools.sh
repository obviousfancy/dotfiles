#!/bin/bash
# =============================================================================
# gamedev-tools.sh — Desarrollo de videojuegos
# Herramientas: Unity Hub
#
# Unity Hub se instala desde el repositorio apt oficial de Unity: después
# "apt upgrade" (o "dotfiles update unityhub") lo mantiene al día.
# Los editores de Unity se instalan desde el propio Hub (requiere cuenta Unity).
# =============================================================================

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SELF_DIR/preflight.sh"

LOG_DIR="$(cd "$SELF_DIR/.." && pwd)/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/gamedev-tools.log"
exec > >(tee -a "$LOG_FILE")

# =============================================================================
# FUNCIONES DE INSTALACIÓN
# =============================================================================

# https://docs.unity3d.com/hub/manual/InstallHub.html#install-hub-linux
install_unityhub() {
    section "Unity Hub"

    if [ "$PKG_MANAGER" != "apt" ]; then
        warn "Unity Hub: instalación automática solo con apt → https://unity.com/download"
        return 1
    fi

    # Huella de la llave oficial de Unity Technologies
    local FINGERPRINT="A08CA7CD4D006A4128EC2850BE3E6EA534E8243F" KEY
    sudo apt install -y curl gpg || return 1
    KEY=$(mktemp -t unityhub-XXXXXX) &&
    curl -fsSL https://hub.unity3d.com/linux/keys/public -o "$KEY" \
        || { error "No se pudo descargar la llave de Unity"; return 1; }
    if ! gpg --show-keys --with-colons "$KEY" | grep -q "^fpr:.*:$FINGERPRINT:"; then
        error "La llave no coincide con la huella oficial: no se agregó el repositorio"
        rm -f "$KEY"
        return 1
    fi

    sudo gpg --dearmor --yes -o /usr/share/keyrings/unityhub.gpg "$KEY" &&
    echo "deb [signed-by=/usr/share/keyrings/unityhub.gpg] https://hub.unity3d.com/linux/repos/deb stable main" \
        | sudo tee /etc/apt/sources.list.d/unityhub.list >/dev/null &&
    sudo apt update &&
    sudo apt install -y unityhub \
        || { error "Unity Hub no se instaló (razón arriba)"; rm -f "$KEY"; return 1; }
    rm -f "$KEY"

    success "Unity Hub instalado correctamente"
    warn "Ábrelo desde el menú de aplicaciones e inicia sesión para instalar un editor"
}

# =============================================================================
# MENÚ
# =============================================================================

show_menu() {
    clear
    echo -e "${BOLD}${BLUE}"
    echo "  ╔══════════════════════════════════════╗"
    echo "  ║      🎮  Game Dev                    ║"
    echo "  ╚══════════════════════════════════════╝"
    echo -e "${NC}"
    print_os_info

    echo -e "  Selecciona qué instalar:\n"
    echo -e "  ${GREEN}1)${NC} Unity Hub         — Gestor de editores y proyectos de Unity"
    echo -e "  ${GREEN}a)${NC} Todo              — Instalar todas las herramientas"
    echo -e "  ${RED}q)${NC} Volver al menú principal\n"
    read -rp "  Selección: " choice
}

main() {
    check_not_root

    # Usado por update-tools.sh para ejecutar un solo instalador
    if [[ "${1:-}" == "--run" ]]; then
        "$2"
        return
    fi
    check_internet

    if [[ "${1:-}" == "--all" ]]; then
        install_unityhub
        return
    fi

    while true; do
        show_menu

        case $choice in
            1|a) install_unityhub ;;
            q) return 0 ;;
            *)
                error "Opción no válida: '$choice'"
                sleep 1
                continue
                ;;
        esac

        echo ""
        read -rp "  Presiona Enter para volver al menú..." _ || return 0
    done
}

main "$@"
