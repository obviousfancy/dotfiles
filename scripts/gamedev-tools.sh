#!/bin/bash
# =============================================================================
# gamedev-tools.sh — Desarrollo de videojuegos
# Herramientas: Unity Hub, Godot, Blender, Krita, Tiled, LDtk, Steam, Inkscape/GIMP/
# Audacity, y guías para Unreal Engine y Aseprite (requieren cuenta o compra)
#
# Todo se instala desde la fuente oficial y se actualiza con "dotfiles update <nombre>".
# Los editores de Unity se instalan desde el propio Hub (requiere cuenta Unity).
# =============================================================================

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SELF_DIR/preflight.sh"

LOG_DIR="$(cd "$SELF_DIR/.." && pwd)/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/gamedev-tools.log"
# Si una ejecución anterior con sudo dejó el log como root, recuperarlo
if [ -f "$LOG_FILE" ] && [ ! -w "$LOG_FILE" ]; then
    sudo chown "$USER":"$USER" "$LOG_FILE"
fi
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

# -----------------------------------------------------------------------------
# Godot: zip oficial de GitHub, un solo ejecutable
install_godot() {
    section "Godot"
    use_upstream || { warn "Godot: descarga manual → https://godotengine.org/download/linux"; return 1; }

    local FILE NAME DEST WORK
    FILE=$(TMPDIR=/var/tmp download_github_asset godotengine/godot 'Godot_v[0-9.]+-stable_linux\.x86_64\.zip$') &&
    verify_github_asset godotengine/godot "$FILE" \
        || { error "Godot no se instaló (razón arriba)"; return 1; }
    command -v unzip &>/dev/null || $PKG_INSTALL unzip

    NAME=$(basename "$FILE" .zip)
    DEST="$OPT_DIR/$NAME"
    if [ ! -d "$DEST" ]; then
        WORK=$(mktemp -d -p /var/tmp dotfiles-XXXXXX) &&
        unzip -q "$FILE" -d "$WORK" &&
        chmod 755 "$WORK" &&
        sudo mkdir -p "$OPT_DIR" &&
        sudo mv "$WORK" "$DEST" \
            || { error "No se pudo extraer Godot"; return 1; }
    fi
    sudo chown -R root:root "$DEST" && sudo chmod -R a+rX "$DEST" &&
    sudo chmod 755 "$DEST/$NAME" &&
    sudo ln -sfn "$DEST/$NAME" "$BIN_DIR/godot" || return 1
    rm -rf "$(dirname "$FILE")"

    local OLD
    for OLD in "$OPT_DIR"/Godot_v*; do
        if [ -e "$OLD" ] && [ "$OLD" != "$DEST" ]; then sudo rm -rf "$OLD"; fi
    done
    write_desktop godot "Godot" "Development;IDE;"
    success "Godot instalado correctamente"
}

# -----------------------------------------------------------------------------
# Blender: tarball de blender.org con su SHA256 (apt de Debian va una versión mayor atrás)
install_blender() {
    section "Blender"
    use_upstream || { warn "Blender: descarga manual → https://www.blender.org/download/"; return 1; }

    local VER SERIES BASE FILE WANT TOP WORK DEST OLD
    VER=$(latest_blender)
    [ -n "$VER" ] || { error "No se pudo consultar la última versión de Blender"; return 1; }
    SERIES=${VER%.*}
    BASE="https://download.blender.org/release/Blender$SERIES"
    FILE=$(download_url "$BASE/blender-$VER-linux-x64.tar.xz") || return 1
    WANT=$(curl -fsSL -m 20 "$BASE/blender-$VER.sha256" | awk '/linux-x64\.tar\.xz/ {print $1}')
    if [ -z "$WANT" ] || [ "$(sha256sum "$FILE" | cut -d' ' -f1)" != "$WANT" ]; then
        error "El SHA256 no coincide: descarga dañada o alterada"
        return 1
    fi
    success "SHA256 verificado"

    WORK=$(mktemp -d -p /var/tmp dotfiles-XXXXXX) &&
    tar -xJf "$FILE" -C "$WORK" || { error "No se pudo extraer Blender"; return 1; }
    TOP=$(ls "$WORK")
    DEST="$OPT_DIR/$TOP"
    if [ ! -d "$DEST" ]; then
        chmod 755 "$WORK/$TOP" &&
        sudo mkdir -p "$OPT_DIR" &&
        sudo mv "$WORK/$TOP" "$DEST" || return 1
    fi
    sudo chown -R root:root "$DEST" && sudo chmod -R a+rX "$DEST" &&
    sudo ln -sfn "$DEST/blender" "$BIN_DIR/blender" || return 1
    rm -rf "$WORK" "$(dirname "$FILE")"

    for OLD in "$OPT_DIR"/blender-*; do
        if [ -e "$OLD" ] && [ "$OLD" != "$DEST" ]; then sudo rm -rf "$OLD"; fi
    done
    write_desktop blender "Blender" "Graphics;3DGraphics;" "$DEST/blender.svg"
    success "Blender $VER instalado correctamente"
}

# -----------------------------------------------------------------------------
# Krita: AppImage de download.kde.org. KDE publica firma GPG (.sig), no SHA256,
# así que aquí la integridad la da HTTPS
install_krita() {
    section "Krita"
    use_upstream || { warn "Krita: descarga manual → https://krita.org/en/download/"; return 1; }

    local VER FILE
    VER=$(latest_krita)
    [ -n "$VER" ] || { error "No se pudo consultar la última versión de Krita"; return 1; }
    FILE=$(download_url "https://download.kde.org/stable/krita/$VER/krita-$VER-x86_64.AppImage") &&
    install_appimage "$FILE" krita "Krita" "Graphics;2DGraphics;" "krita-" \
        || { error "Krita no se instaló (razón arriba)"; return 1; }
    rm -rf "$(dirname "$FILE")"
    success "Krita $VER instalado correctamente"
}

# -----------------------------------------------------------------------------
install_tiled() {
    section "Tiled"
    use_upstream || { warn "Tiled: descarga manual → https://www.mapeditor.org/download.html"; return 1; }

    local FILE
    FILE=$(TMPDIR=/var/tmp download_github_asset mapeditor/tiled 'Tiled-[0-9.]+_Linux_x86_64\.AppImage$') &&
    verify_github_asset mapeditor/tiled "$FILE" &&
    install_appimage "$FILE" tiled "Tiled" "Development;Graphics;" "Tiled-" \
        || { error "Tiled no se instaló (razón arriba)"; return 1; }
    rm -rf "$(dirname "$FILE")"
    success "Tiled instalado correctamente"
}

# -----------------------------------------------------------------------------
# LDtk: el zip de GitHub trae un AppImage. GitHub no publica su SHA256
install_ldtk() {
    section "LDtk"
    use_upstream || { warn "LDtk: descarga manual → https://ldtk.io/"; return 1; }
    command -v unzip &>/dev/null || $PKG_INSTALL unzip

    local VER ZIP DIR FILE
    VER=$(latest_ldtk)
    [ -n "$VER" ] || { error "No se pudo consultar la última versión de LDtk"; return 1; }
    ZIP=$(TMPDIR=/var/tmp download_github_asset deepnight/ldtk 'ubuntu-distribution\.zip$') || return 1
    warn "LDtk no publica SHA256: la integridad la da solo HTTPS"
    DIR=$(dirname "$ZIP")
    unzip -q "$ZIP" -d "$DIR" || { error "No se pudo abrir el zip de LDtk"; return 1; }
    FILE="$DIR/LDtk-$VER.AppImage"
    mv "$DIR"/*.AppImage "$FILE" &&
    install_appimage "$FILE" ldtk "LDtk" "Development;Graphics;" "LDtk-" \
        || { error "LDtk no se instaló (razón arriba)"; return 1; }
    rm -rf "$DIR"
    success "LDtk $VER instalado correctamente"
}

# -----------------------------------------------------------------------------
# Steam: .deb oficial de Valve. Necesita la arquitectura i386 y agrega su
# repositorio apt, así que después "apt upgrade" lo mantiene al día
install_steam() {
    section "Steam"
    if [ "$PKG_MANAGER" != "apt" ]; then
        warn "Steam: instalación manual → https://store.steampowered.com/about/"
        return 1
    fi
    local FILE
    sudo dpkg --add-architecture i386 &&
    sudo apt update &&
    FILE=$(download_url https://cdn.fastly.steamstatic.com/client/installer/steam.deb) &&
    sudo apt install -y "$FILE" \
        || { error "Steam no se instaló (razón arriba)"; return 1; }
    rm -rf "$(dirname "$FILE")"
    success "Steam instalado correctamente"
    warn "Al abrirlo por primera vez se actualiza solo (descarga ~300 MB)"
}

# -----------------------------------------------------------------------------
# Arte y audio de los repositorios de Debian: se actualizan con "dotfiles update system"
install_arte_audio() {
    section "Inkscape, GIMP y Audacity"
    case $PKG_MANAGER in
        apt)    sudo apt install -y inkscape gimp audacity ;;
        dnf)    sudo dnf install -y inkscape gimp audacity ;;
        pacman) sudo pacman -S --noconfirm inkscape gimp audacity ;;
        *)      warn "Instálalos con tu gestor de paquetes"; return 1 ;;
    esac || { error "No se instalaron (razón arriba)"; return 1; }
    success "Inkscape, GIMP y Audacity instalados"
}

# -----------------------------------------------------------------------------
# Unreal Engine: Epic exige cuenta y la descarga pesa decenas de GB, así que es
# una guía. Si ya descargaste el zip, lo extrae en ~/UnrealEngine
install_unreal() {
    section "Unreal Engine"
    warn "Unreal Engine requiere una cuenta de Epic Games."
    echo ""
    echo -e "  ${CYAN}1.${NC} Crea tu cuenta y vincula GitHub:  https://www.unrealengine.com/"
    echo -e "  ${CYAN}2.${NC} Descarga el zip de Linux:         https://www.unrealengine.com/linux"
    echo -e "  ${CYAN}3.${NC} Guárdalo en ~/Downloads (Linux_Unreal_Engine_*.zip)"
    echo ""
    local ans FILE DEST
    read -rp "  ¿Ya lo descargaste? [s/N]: " ans
    [[ "$ans" =~ ^[sS]$ ]] || { warn "Vuelve a esta opción cuando tengas el archivo"; return 0; }

    FILE=$(find ~/Downloads -name "Linux_Unreal_Engine_*.zip" 2>/dev/null | sort -V | tail -1)
    [ -n "$FILE" ] || { error "No hay ningún Linux_Unreal_Engine_*.zip en ~/Downloads"; return 1; }
    DEST="$HOME/UnrealEngine"
    command -v unzip &>/dev/null || $PKG_INSTALL unzip
    mkdir -p "$DEST" && unzip -q "$FILE" -d "$DEST" \
        || { error "No se pudo extraer $(basename "$FILE")"; return 1; }
    success "Unreal Engine extraído en $DEST"
    log "Ejecútalo con: $DEST/*/Engine/Binaries/Linux/UnrealEditor"
}

# -----------------------------------------------------------------------------
# MagicaVoxel: solo existe para Windows y macOS, así que en Linux se usa con Wine.
# Escribe su configuración y caché en su propia carpeta: se instala en tu HOME
# (sin sudo) y las versiones anteriores se conservan por si tienes tus archivos ahí
install_magicavoxel() {
    section "MagicaVoxel (con Wine)"
    if [ "$PKG_MANAGER" != "apt" ]; then
        warn "MagicaVoxel: instala Wine y descarga el zip de https://ephtracy.github.io/"
        return 1
    fi

    local URL VER ZIP DIR
    URL=$(magicavoxel_url)
    [ -n "$URL" ] || { error "No se pudo consultar la última versión de MagicaVoxel"; return 1; }
    VER=$(basename "$URL" | sed -E 's/^MagicaVoxel-(.*)-win64\.zip$/\1/')

    command -v wine &>/dev/null || { sudo apt install -y wine wine64 || return 1; }
    command -v unzip &>/dev/null || $PKG_INSTALL unzip

    ZIP=$(download_url "$URL") || { error "No se pudo descargar MagicaVoxel"; return 1; }
    warn "GitHub no publica el SHA256 de este zip: la integridad la da solo HTTPS"
    mkdir -p "$MV_HOME" &&
    { [ -d "$MV_HOME/MagicaVoxel-$VER-win64" ] || unzip -q "$ZIP" -d "$MV_HOME"; } &&
    [ -f "$MV_HOME/MagicaVoxel-$VER-win64/MagicaVoxel.exe" ] \
        || { error "El zip no contiene MagicaVoxel.exe"; return 1; }
    ln -sfn "MagicaVoxel-$VER-win64" "$MV_HOME/current"
    rm -rf "$(dirname "$ZIP")"

    # Prefijo de Wine propio, sin los avisos de Mono/Gecko que MagicaVoxel no usa
    log "Preparando Wine (la primera vez tarda un poco)..."
    WINEPREFIX="$HOME/.wine-magicavoxel" WINEARCH=win64 WINEDEBUG=-all \
        WINEDLLOVERRIDES="mscoree,mshtml=" timeout 180 wineboot -u >/dev/null 2>&1 \
        || warn "Wine no terminó de preparar el prefijo; se completará al abrir MagicaVoxel"

    mkdir -p "$HOME/.local/bin" ~/.local/share/applications
    cat > "$HOME/.local/bin/magicavoxel" << 'LAUNCH'
#!/bin/bash
export WINEPREFIX="$HOME/.wine-magicavoxel" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml="
cd "$HOME/.local/share/magicavoxel/current" && exec wine MagicaVoxel.exe "$@"
LAUNCH
    chmod 755 "$HOME/.local/bin/magicavoxel"
    cat > ~/.local/share/applications/magicavoxel.desktop << DESK
[Desktop Entry]
Type=Application
Name=MagicaVoxel
Comment=Editor de voxels y path tracer (con Wine)
Exec=$HOME/.local/bin/magicavoxel
Icon=applications-graphics
Terminal=false
Categories=Graphics;3DGraphics;
DESK
    update-desktop-database ~/.local/share/applications 2>/dev/null || true

    success "MagicaVoxel $VER instalado. Ábrelo con:  magicavoxel"
    warn "Versiones anteriores en $MV_HOME: bórralas cuando copies tus archivos"
}

# -----------------------------------------------------------------------------
# Unreal Engine compilado desde el código fuente (guía oficial de Epic para Linux:
# Setup.sh → GenerateProjectFiles.sh → make). El repositorio es privado: hay que
# vincular tu cuenta de GitHub con tu cuenta de Epic. Tarda horas y ocupa +150 GB
install_unreal_source() {
    section "Unreal Engine (desde el código fuente)"
    if [ "$PKG_MANAGER" != "apt" ]; then
        warn "Solo con apt: el Setup.sh de Epic instala dependencias en Ubuntu/Debian"
        return 1
    fi

    log "Comprobando acceso al repositorio de Epic..."
    local TAG ans DEST FREE LAST
    LAST=$(latest_unreal)
    if [ -z "$LAST" ]; then
        error "Sin acceso al repositorio de Epic (o sin llave SSH en GitHub)."
        echo ""
        echo -e "  ${CYAN}1.${NC} Entra con tu cuenta de Epic en:  https://www.unrealengine.com/en-US/ue-on-github"
        echo -e "  ${CYAN}2.${NC} Vincula tu cuenta de GitHub (Connected accounts)"
        echo -e "  ${CYAN}3.${NC} Acepta la invitación a la organización EpicGames (llega a tu correo de GitHub)"
        echo -e "  ${CYAN}4.${NC} Comprueba:  ssh -T git@github.com   y vuelve a esta opción"
        echo ""
        return 1
    fi
    success "Acceso correcto. Última versión estable: $LAST"

    FREE=$(df --output=avail -BG "$HOME" | tail -1 | tr -dc '0-9')
    if [ "${FREE:-0}" -lt 200 ]; then
        error "Quedan ${FREE:-0} GB libres en tu HOME; se recomiendan 200 GB o más"
        return 1
    fi

    read -rp "  Versión a compilar [$LAST]: " TAG
    TAG=${TAG:-$LAST}
    [[ "$TAG" =~ ^[0-9]+\.[0-9]+\.[0-9]+-release$ ]] || { error "Etiqueta no válida: $TAG"; return 1; }

    DEST="$UNREAL_ROOT/UnrealEngine-$TAG"
    if [ -x "$DEST/Engine/Binaries/Linux/UnrealEditor" ]; then
        success "Ya está compilado en $DEST"
        return 0
    fi

    warn "Descarga de decenas de GB y compilación de varias horas (${FREE} GB libres)."
    read -rp "  ¿Continuar? [s/N]: " ans
    [[ "$ans" =~ ^[sS]$ ]] || { warn "Cancelado"; return 0; }

    mkdir -p "$UNREAL_ROOT" &&
    { [ -d "$DEST/.git" ] || git clone --depth 1 --branch "$TAG" "$UNREAL_REPO" "$DEST"; } &&
    ( cd "$DEST" && ./Setup.sh && ./GenerateProjectFiles.sh && make ) \
        || {
            error "La compilación se detuvo (razón arriba)"
            warn "Puedes reanudar sin repetir lo hecho:  cd $DEST && ./Setup.sh && ./GenerateProjectFiles.sh && make"
            return 1
        }

    mkdir -p "$HOME/.local/bin"
    printf '#!/bin/bash\nexec "%s" "$@"\n' "$DEST/Engine/Binaries/Linux/UnrealEditor" > "$HOME/.local/bin/unreal-editor"
    chmod 755 "$HOME/.local/bin/unreal-editor"
    success "Unreal Engine $TAG compilado. Ábrelo con:  unreal-editor"
}

# -----------------------------------------------------------------------------
# Aseprite: se vende compilado (aseprite.org, itch.io, Steam). Solo publica el código
# fuente, y compilarlo (Skia, clang, cmake) tarda y rompe seguido: se deja como guía
install_aseprite() {
    section "Aseprite"
    warn "Aseprite: el binario es de pago, el código fuente es público."
    echo "  Es el mismo programa. Su licencia (EULA, sección 2g) permite compilar y modificar"
    echo "  el código solo para uso personal, y prohíbe redistribuirlo."
    echo ""
    echo -e "  ${CYAN}Comprar (listo para usar, con actualizaciones y apoyas al autor):${NC}"
    echo -e "    • https://www.aseprite.org/    • https://dacap.itch.io/aseprite"
    echo -e "    • Steam (después de instalar Steam con la opción 7)"
    echo -e "  ${CYAN}Compilar tú mismo (gratis para uso personal):${NC}"
    echo -e "    https://github.com/aseprite/aseprite/blob/main/INSTALL.md"
    echo -e "  ${CYAN}Alternativa libre:${NC} LibreSprite (opción de pixel art sin costo)"
    echo ""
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
    echo -e "  ${GREEN} 1)${NC} Unity Hub         — Gestor de editores y proyectos de Unity"
    echo -e "  ${GREEN} 2)${NC} Godot             — Motor de juegos open source (2D/3D)"
    echo -e "  ${GREEN} 3)${NC} Blender           — Modelado, animación y render 3D"
    echo -e "  ${GREEN} 4)${NC} Krita             — Pintura digital y sprites"
    echo -e "  ${GREEN} 5)${NC} Tiled             — Editor de mapas 2D"
    echo -e "  ${GREEN} 6)${NC} LDtk              — Editor de niveles 2D"
    echo -e "  ${GREEN} 7)${NC} Steam             — Cliente de Steam"
    echo -e "  ${GREEN} 8)${NC} Inkscape/GIMP/Audacity — Vectores, imagen y audio"
    echo -e "  ${GREEN} 9)${NC} Unreal Engine     — Binario oficial (zip de Epic, descarga manual)"
    echo -e "  ${GREEN}10)${NC} Aseprite          — Guía (de pago)"
    echo -e "  ${GREEN}11)${NC} Unreal Engine     — Compilar desde el código fuente (horas, +150 GB)"
    echo -e "  ${GREEN}12)${NC} MagicaVoxel       — Editor de voxels (con Wine)"
    echo -e "  ${GREEN} a)${NC} Todo              — Las automáticas (1 a 8 y 12)"
    echo -e "  ${RED} q)${NC} Volver al menú principal\n"
    read -rp "  Selección: " choice
}

install_all_auto() {
    install_unityhub
    install_godot
    install_blender
    install_krita
    install_tiled
    install_ldtk
    install_steam
    install_arte_audio
    install_magicavoxel
}

main() {
    check_not_root

    # Usado por update-tools.sh para ejecutar un solo instalador
    if [[ "${1:-}" == "--run" ]]; then
        "$2"
        return
    fi
    check_internet

    # Unreal y Aseprite no entran en "todo": necesitan cuenta, compra u horas de compilación
    if [[ "${1:-}" == "--all" ]]; then
        install_all_auto
        warn "Unreal Engine y Aseprite requieren cuenta o compra: usa 'dotfiles game'"
        return
    fi

    while true; do
        show_menu

        case $choice in
            1)  install_unityhub ;;
            2)  install_godot ;;
            3)  install_blender ;;
            4)  install_krita ;;
            5)  install_tiled ;;
            6)  install_ldtk ;;
            7)  install_steam ;;
            8)  install_arte_audio ;;
            9)  install_unreal ;;
            10) install_aseprite ;;
            11) install_unreal_source ;;
            12) install_magicavoxel ;;
            a)  install_all_auto ;;
            q)  return 0 ;;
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
