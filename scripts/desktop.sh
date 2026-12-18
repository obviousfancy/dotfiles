#!/bin/bash
# =============================================================================
# desktop.sh — Escritorio GNOME: Alt+Tab, dock y apariencia
#
# USO: dotfiles desktop          aplica la configuración (se puede repetir)
#      dotfiles desktop cristal  además, el estilo de cristal oscuro (como la sesión Hyprland)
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
        gnome-shell-extension-blur-my-shell papirus-icon-theme bibata-cursor-theme fonts-inter
        fonts-jetbrains-mono"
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

# ---------------------------------------------------------------------------
# Cristal oscuro: GNOME lo más parecido posible a la sesión Hyprland
# ---------------------------------------------------------------------------
BAR_UUID="openbar@neuromorph"
STATS_UUID="Vitals@CoreCoding.com"
BLUR="org.gnome.shell.extensions.blur-my-shell"
GLASS_DOCK_KEYS="transparency-mode background-opacity custom-background-color background-color
    dash-max-icon-size running-indicator-style extend-height"

# Extensiones que Debian no empaqueta: se bajan de extensions.gnome.org (revisadas
# allí), la última publicada para tu versión de GNOME, en tu carpeta de usuario
install_ego() {      # install_ego <uuid>
    has_extension "$1" && return 0
    ensure_curl
    local VER URL TMP
    VER=$(gnome-shell --version | grep -oE '[0-9]+' | head -1)
    URL=$(curl -fsS -m 20 "https://extensions.gnome.org/extension-info/?uuid=$1&shell_version=$VER" \
        | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["download_url"])') \
        || { error "No hay versión de $1 para GNOME $VER"; return 1; }
    TMP=$(mktemp -d -t dotfiles-XXXXXX) &&
    curl -fsSL -m 90 -o "$TMP/$1.zip" "https://extensions.gnome.org$URL" &&
    gnome-extensions install --force "$TMP/$1.zip" || { error "No se pudo instalar $1"; return 1; }
    rm -rf "$TMP"
    success "Extensión instalada: $1"
}

# gsettings de una extensión instalada en la carpeta del usuario
ext_set() {          # ext_set <uuid> <esquema> <clave> <valor>
    local DIR="${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions/$1/schemas"
    [ -d "$DIR" ] || DIR="/usr/share/gnome-shell/extensions/$1/schemas"
    [ -f "$DIR/gschemas.compiled" ] || glib-compile-schemas "$DIR"
    gsettings --schemadir "$DIR" set "$2" "$3" "$4"
}

# Barra superior en bloques separados
setup_bar() {
    has_extension "$BAR_UUID" || return 1
    local S=org.gnome.shell.extensions.openbar K V
    local DARK="['0.070', '0.070', '0.078']" GREY="['0.55', '0.55', '0.55']" WHITE="['0.92', '0.92', '0.92']"
    while IFS='|' read -r K V; do
        ext_set "$BAR_UUID" $S "$K" "$V"
    done << CONF
bartype|'Islands'
position|'Top'
height|34.0
margin|6.0
hpad|2.0
vpad|4.0
bradius|10.0
bwidth|1
bcolor|$GREY
balpha|0.35
neon|false
shadow|false
gradient|false
candybar|false
bgcolor|$DARK
bgalpha|0.0
iscolor|$DARK
isalpha|0.75
boxalpha|0.0
fgcolor|$WHITE
fgalpha|1.0
mbgcolor|$DARK
mbgalpha|0.93
mfgcolor|$WHITE
mscolor|['0.45', '0.45', '0.45']
set-overview|false
CONF
    fc-list : family | grep -q '^JetBrains Mono' && ext_set "$BAR_UUID" $S font 'JetBrains Mono 11'
    set_extension on "$BAR_UUID"
}

# CPU, memoria y disco a la izquierda de la barra
setup_stats() {
    has_extension "$STATS_UUID" || return 1
    local S=org.gnome.shell.extensions.vitals
    ext_set "$STATS_UUID" $S include-public-ip false    # si no, consulta un servicio externo
    ext_set "$STATS_UUID" $S show-network false
    ext_set "$STATS_UUID" $S position-in-panel 0
    ext_set "$STATS_UUID" $S hot-sensors "['_processor_usage_', '_memory_usage_', '_storage_used_']"
    set_extension on "$STATS_UUID"
}

# Dock translúcido y desenfoque en la terminal y en Archivos
setup_glass() {
    if gsettings list-schemas | grep -qx "$DOCK"; then
        gsettings set $DOCK transparency-mode 'FIXED'
        gsettings set $DOCK background-opacity 0.55
        gsettings set $DOCK custom-background-color true
        gsettings set $DOCK background-color '#121214'
        gsettings set $DOCK dash-max-icon-size 44
        gsettings set $DOCK running-indicator-style 'DOTS'
        gsettings set $DOCK extend-height false
    fi
    if has_extension "$BLUR_UUID"; then
        ext_set "$BLUR_UUID" $BLUR.panel blur false      # la barra la dibuja Open Bar
        ext_set "$BLUR_UUID" $BLUR.applications blur true
        ext_set "$BLUR_UUID" $BLUR.applications opacity 225
        ext_set "$BLUR_UUID" $BLUR.applications dynamic-opacity false
        ext_set "$BLUR_UUID" $BLUR.applications whitelist "['org.gnome.Terminal', 'gnome-terminal-server', 'org.gnome.Nautilus']"
    fi
}

setup_look() {       # setup_look [imagen de fondo]
    local DEST="${XDG_DATA_HOME:-$HOME/.local/share}/backgrounds"
    local IMG="${1:-$SELF_DIR/../configs/hyprland/hypr/default-wallpaper.svg}" WALL
    mkdir -p "$DEST"
    WALL="$DEST/dotfiles-fondo.${IMG##*.}"
    cp -- "$IMG" "$WALL" || return 1
    gsettings set org.gnome.desktop.background picture-uri "file://$WALL"
    gsettings set org.gnome.desktop.background picture-uri-dark "file://$WALL"
    gsettings set $IFACE accent-color 'slate'
    gsettings set $IFACE clock-format '24h'
    gsettings set $IFACE clock-show-date true
    gsettings set $IFACE clock-show-weekday true
}

cristal_desktop() {  # cristal_desktop [imagen de fondo]
    if [ -n "${1:-}" ] && [ ! -f "$1" ]; then
        error "No existe la imagen $1"
        return 1
    fi
    # Copia de tus ajustes actuales, por si quieres revisarlos o recuperarlos
    local BACKUP="${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles/gnome-antes-$(date +%Y%m%d-%H%M%S).ini"
    if command -v dconf &>/dev/null; then
        mkdir -p "$(dirname "$BACKUP")" && dconf dump /org/gnome/ > "$BACKUP" && log "Copia de tus ajustes: $BACKUP"
    fi

    setup_alt_tab
    if [ "$PKG_MANAGER" = "apt" ] && ! dpkg -s gnome-shell-extension-blur-my-shell papirus-icon-theme \
            bibata-cursor-theme fonts-inter fonts-jetbrains-mono &>/dev/null; then
        install_desktop_packages || warn "No se instalaron algunos paquetes (razón arriba); sigo con lo que hay"
    fi
    setup_dock
    setup_appearance

    section "Cristal oscuro"
    install_ego "$BAR_UUID"
    install_ego "$STATS_UUID"
    setup_bar || warn "Sin Open Bar: la barra queda como estaba"
    setup_stats || warn "Sin Vitals: no habrá monitores en la barra"
    setup_glass
    setup_look "${1:-}"
    echo ""
    success "Estilo aplicado"
    warn "Cierra sesión y vuelve a entrar para cargar las extensiones"
}

# Deshace lo propio de "cristal"
reset_cristal() {
    local K
    gsettings reset org.gnome.desktop.background picture-uri
    gsettings reset org.gnome.desktop.background picture-uri-dark
    for K in accent-color clock-format clock-show-date clock-show-weekday; do gsettings reset $IFACE $K; done
    if gsettings list-schemas | grep -qx "$DOCK"; then
        for K in $GLASS_DOCK_KEYS; do gsettings reset $DOCK $K; done
    fi
    set_extension off "$BAR_UUID"
    set_extension off "$STATS_UUID"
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
    reset_cristal
    success "Valores de fábrica restaurados (los paquetes siguen instalados)"
}

main() {
    check_not_root
    if ! command -v gnome-shell &>/dev/null; then
        error "Esta sección es solo para GNOME"
        exit 1
    fi
    case "${1:-}" in
        "")      ;;
        reset)   reset_desktop; return ;;
        cristal) cristal_desktop "${2:-}"; return ;;
        *)       error "Uso: dotfiles desktop [cristal [imagen]|reset]"; exit 1 ;;
    esac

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
