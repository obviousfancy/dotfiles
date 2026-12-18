#!/bin/bash
# =============================================================================
# desktop.sh — Escritorio GNOME: Alt+Tab, dock y apariencia
#
# USO: dotfiles desktop          aplica la configuración (se puede repetir)
#      dotfiles desktop reset    vuelve a los valores de fábrica de GNOME
# =============================================================================

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SELF_DIR/preflight.sh"

KEYS="org.gnome.desktop.wm.keybindings"
IFACE="org.gnome.desktop.interface"
SWITCHER="org.gnome.shell.window-switcher"
DOCK="org.gnome.shell.extensions.dash-to-dock"
DOCK_UUID="dash-to-dock@micxgx.gmail.com"
BLUR_UUID="blur-my-shell@aunetx"
DOCK_KEYS="dock-position dock-fixed autohide intellihide require-pressure-to-show"

# Alt+Tab recorre todas las ventanas; Super+Tab sigue agrupando por aplicación
setup_alt_tab() {
    section "Alt+Tab"
    gsettings set $KEYS switch-applications "['<Super>Tab']"
    gsettings set $KEYS switch-applications-backward "['<Shift><Super>Tab']"
    gsettings set $KEYS switch-windows "['<Alt>Tab']"
    gsettings set $KEYS switch-windows-backward "['<Shift><Alt>Tab']"
    gsettings set $SWITCHER current-workspace-only false
    success "Alt+Tab muestra todas las ventanas"
}

# Paquetes de la distro: las extensiones van atadas a la versión de GNOME
install_desktop_packages() {
    section "Paquetes de escritorio"
    local WANTED="gnome-tweaks gnome-shell-extension-manager gnome-shell-extensions
        gnome-shell-extension-blur-my-shell papirus-icon-theme bibata-cursor-theme fonts-inter"
    # Ubuntu ya trae su propio dock (ubuntu-dock), basado en Dash to Dock
    is_ubuntu || WANTED="$WANTED gnome-shell-extension-dashtodock"

    local PKG LIST=""
    for PKG in $WANTED; do
        if LC_ALL=C apt-cache policy "$PKG" 2>/dev/null | grep -q 'Candidate: [0-9]'; then
            LIST="$LIST $PKG"
        else
            warn "$PKG no está en los repositorios: se omite"
        fi
    done
    $PKG_INSTALL $LIST
}

# Añade o quita una extensión de la lista de activas. Se escribe la clave directamente
# porque "gnome-extensions enable" falla hasta que GNOME detecta la extensión recién instalada
extension_list() {      # extension_list add|remove <clave> <uuid>
    python3 -I - "$(gsettings get org.gnome.shell "$2")" "$1" "$3" << 'PY'
import ast, sys
current, action, uuid = sys.argv[1:]
items = [x for x in ast.literal_eval(current.removeprefix("@as ")) if x != uuid]
if action == "add":
    items.append(uuid)
print(items if items else "@as []")
PY
}

set_extension() {       # set_extension on|off <uuid>
    local ON=add OFF=remove
    [ "$1" = off ] && { ON=remove; OFF=add; }
    gsettings set org.gnome.shell enabled-extensions "$(extension_list $ON enabled-extensions "$2")"
    # "off" solo la quita de las activas; no la marca como desactivada a la fuerza
    [ "$1" = on ] && gsettings set org.gnome.shell disabled-extensions "$(extension_list $OFF disabled-extensions "$2")"
}

has_extension() {
    [ -d "/usr/share/gnome-shell/extensions/$1" ] || [ -d "$HOME/.local/share/gnome-shell/extensions/$1" ]
}

# El dock aparece al bajar el ratón y se esconde si una ventana lo tapa
setup_dock() {
    section "Dock"
    if ! gsettings list-schemas | grep -qx "$DOCK"; then
        warn "Dash to Dock no está instalado: se omite"
        return 1
    fi
    gsettings set $DOCK dock-position 'BOTTOM'
    gsettings set $DOCK dock-fixed false
    gsettings set $DOCK autohide true
    gsettings set $DOCK intellihide true
    gsettings set $DOCK require-pressure-to-show false
    has_extension "$DOCK_UUID" && set_extension on "$DOCK_UUID"
    success "Dock configurado"
}

# Cada ajuste se aplica solo si el tema o la fuente existen
setup_appearance() {
    section "Apariencia"
    [ -d /usr/share/icons/Papirus-Dark ] && gsettings set $IFACE icon-theme 'Papirus-Dark'
    [ -d /usr/share/icons/Bibata-Modern-Classic ] && gsettings set $IFACE cursor-theme 'Bibata-Modern-Classic'
    fc-list : family | grep -qx 'Inter' && gsettings set $IFACE font-name 'Inter 11'
    gsettings set $IFACE color-scheme 'prefer-dark'
    has_extension "$BLUR_UUID" && set_extension on "$BLUR_UUID"
    success "Apariencia aplicada"
}

reset_desktop() {
    section "Restaurar escritorio"
    local K
    for K in switch-applications switch-applications-backward switch-windows switch-windows-backward; do
        gsettings reset $KEYS $K
    done
    gsettings reset $SWITCHER current-workspace-only
    for K in icon-theme cursor-theme font-name color-scheme; do gsettings reset $IFACE $K; done
    if gsettings list-schemas | grep -qx "$DOCK"; then
        for K in $DOCK_KEYS; do gsettings reset $DOCK $K; done
    fi
    set_extension off "$DOCK_UUID"
    set_extension off "$BLUR_UUID"
    success "Valores de fábrica restaurados (los paquetes siguen instalados)"
}

main() {
    check_not_root
    if ! command -v gnome-shell &>/dev/null; then
        error "Esta sección es solo para GNOME"
        exit 1
    fi
    if [[ "${1:-}" == "reset" ]]; then
        reset_desktop
        return
    fi

    # Primero lo que no necesita sudo, para que quede aplicado aunque falle apt
    setup_alt_tab
    if [ "$PKG_MANAGER" = "apt" ]; then
        install_desktop_packages || warn "Falló la instalación de paquetes (razón arriba)"
    else
        warn "Paquetes solo automatizados con apt: instálalos a mano"
    fi
    setup_dock
    setup_appearance
    echo ""
    warn "Cierra sesión y vuelve a entrar para cargar las extensiones nuevas"
}

main "$@"
