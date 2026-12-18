#!/bin/bash
# =============================================================================
# hyprland.sh — Sesión Hyprland (cristal oscuro) junto a GNOME
#
# USO: dotfiles hyprland                      instala paquetes y enlaza la configuración
#      dotfiles hyprland link                 solo enlaza la configuración (sin sudo)
#      dotfiles hyprland wallpaper <imagen>   cambia el fondo
#      dotfiles hyprland unlink               quita los enlaces y restaura lo anterior
# =============================================================================

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SELF_DIR/preflight.sh"

SRC="$(cd "$SELF_DIR/../configs/hyprland" && pwd)"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"

# Hyprland y su ecosistema (en Debian 13 vienen de backports)
HYPR_PKGS="hyprland hyprland-guiutils hyprlock hypridle hyprpolkitagent xdg-desktop-portal-hyprland"
# El resto, de la rama estable
BASE_PKGS="waybar wlogout fuzzel mako-notifier kitty swaybg grim slurp wl-clipboard
    playerctl pavucontrol network-manager-gnome cava libnotify-bin xdg-desktop-portal-gtk
    fonts-jetbrains-mono fonts-font-awesome bibata-cursor-theme papirus-icon-theme"

install_hyprland_packages() {
    section "Paquetes de Hyprland"
    if [ "$PKG_MANAGER" != "apt" ]; then
        error "Instalación automatizada solo con apt (Debian 13)"
        return 1
    fi
    local CODENAME TARGET=""
    CODENAME=$(. /etc/os-release; echo "$VERSION_CODENAME")
    $PKG_UPDATE || return 1
    if apt-cache madison hyprland | grep -q "$CODENAME-backports"; then
        TARGET="-t $CODENAME-backports"
    elif ! LC_ALL=C apt-cache policy hyprland | grep -q 'Candidate: [0-9]'; then
        error "Hyprland no está en tus repositorios"
        is_ubuntu || warn "En Debian activa $CODENAME-backports: https://backports.debian.org/Instructions/"
        return 1
    fi
    $PKG_INSTALL $BASE_PKGS && $PKG_INSTALL $TARGET $HYPR_PKGS || return 1

    # Debian activa estos servicios para cualquier sesión gráfica, también GNOME.
    # hyprland.lua ya los arranca, así que se desactivan
    local UNIT
    for UNIT in waybar.service hypridle.service hyprpaper.service mako.service; do
        if [ -e "/usr/lib/systemd/user/$UNIT" ]; then sudo systemctl --global disable "$UNIT"; fi
    done
}

# Enlaza cada archivo del repo en ~/.config; lo que ya existiera queda como .bak
link_configs() {
    section "Configuración"
    local FILE REL DEST
    while IFS= read -r FILE; do
        REL=${FILE#"$SRC"/}
        DEST="$CONF/$REL"
        mkdir -p "$(dirname "$DEST")"
        if [ -e "$DEST" ] && [ ! -L "$DEST" ]; then
            mv --backup=numbered "$DEST" "$DEST.bak"
            warn "Ya existía $DEST: guardado como $DEST.bak"
        fi
        ln -sfn "$FILE" "$DEST"
    done < <(find "$SRC" -type f)
    write_local
    success "Configuración enlazada en $CONF"
}

# Ajustes de este equipo, fuera del repo. No se sobrescribe si ya existe
write_local() {
    local FILE="$CONF/hypr/local.lua" LAYOUT
    [ -e "$FILE" ] && return 0
    # Mismo teclado que en GNOME
    LAYOUT=$(gsettings get org.gnome.desktop.input-sources sources 2>/dev/null \
        | grep -oE "'xkb', '[a-z]+" | head -1 | grep -oE '[a-z]+$')
    {
        echo "-- Ajustes solo de este equipo (monitores, teclado, GPU). No está en el repo"
        echo "hl.config({ input = { kb_layout = \"${LAYOUT:-us}\" } })"
        if [ -e /proc/driver/nvidia/version ]; then
            echo 'hl.env("LIBVA_DRIVER_NAME", "nvidia")'
            echo 'hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")'
        fi
        echo '-- hl.monitor({ output = "DP-1", mode = "2560x1440@144", position = "0x0", scale = 1 })'
    } > "$FILE"
}

unlink_configs() {
    section "Quitar configuración"
    local FILE DEST
    while IFS= read -r FILE; do
        DEST="$CONF/${FILE#"$SRC"/}"
        [ -L "$DEST" ] && [ "$(readlink "$DEST")" = "$FILE" ] || continue
        rm "$DEST"
        [ -e "$DEST.bak" ] && mv "$DEST.bak" "$DEST"
    done < <(find "$SRC" -type f)
    success "Enlaces quitados (los paquetes siguen instalados)"
}

set_wallpaper() {
    if [ ! -f "${1:-}" ]; then
        error "Uso: dotfiles hyprland wallpaper <imagen>"
        return 1
    fi
    mkdir -p "$CONF/hypr"
    cp -- "$1" "$CONF/hypr/wallpaper" || return 1
    success "Fondo cambiado"
    if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
        setsid -f "$CONF/hypr/scripts/wallpaper.sh" >/dev/null 2>&1
    fi
}

main() {
    check_not_root
    case "${1:-}" in
        "")        install_hyprland_packages || { error "No se instalaron los paquetes (razón arriba)"; exit 1; }
                   link_configs
                   echo ""
                   success "Listo. Cierra sesión y elige 'Hyprland' en el engrane de la pantalla de inicio"
                   log "Super+Enter terminal · Super+D aplicaciones · Super+Q cerrar · Super+Esc apagar" ;;
        link)      link_configs ;;
        unlink)    unlink_configs ;;
        wallpaper) set_wallpaper "${2:-}" ;;
        *)         error "Uso: dotfiles hyprland [link|unlink|wallpaper <imagen>]"; exit 1 ;;
    esac
}

main "$@"
