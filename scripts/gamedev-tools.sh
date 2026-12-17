#!/bin/bash
# =============================================================================
# gamedev-tools.sh — Desarrollo de videojuegos
# Herramientas: Unity Hub, Diversion, Godot, Blender, Krita, Tiled, LDtk, Steam, Inkscape/GIMP/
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
    section "Godot (Mono: GDScript y C#)"
    use_upstream || { warn "Godot: descarga manual → https://godotengine.org/download/linux"; return 1; }
    command -v unzip &>/dev/null || $PKG_INSTALL unzip

    local FILE NAME DEST WORK TOP BIN ICON OLD
    FILE=$(TMPDIR=/var/tmp download_github_asset godotengine/godot 'Godot_v[0-9.]+-stable_mono_linux_x86_64\.zip$') &&
    verify_github_asset godotengine/godot "$FILE" \
        || { error "Godot no se instaló (razón arriba)"; return 1; }

    NAME=$(basename "$FILE" .zip)                 # Godot_v4.8-stable_mono_linux_x86_64
    DEST="$OPT_DIR/$NAME"
    if [ ! -d "$DEST" ]; then
        WORK=$(mktemp -d -p /var/tmp dotfiles-XXXXXX) &&
        unzip -q "$FILE" -d "$WORK" &&
        TOP="$WORK/$NAME" && [ -d "$TOP" ] &&
        chmod 755 "$TOP" &&
        sudo mkdir -p "$OPT_DIR" &&
        sudo mv "$TOP" "$DEST" \
            || { error "No se pudo extraer Godot"; return 1; }
        rm -rf "$WORK"
    fi
    BIN=$(basename "$(find "$DEST" -maxdepth 1 -name 'Godot_v*_linux.x86_64' | head -1)")
    [ -n "$BIN" ] || { error "No se encontró el ejecutable de Godot"; return 1; }
    # Lanzador (no enlace): GodotSharp se busca junto al ejecutable
    sudo chown -R root:root "$DEST" && sudo chmod -R a+rX "$DEST" &&
    sudo chmod 755 "$DEST/$BIN" &&
    sudo rm -f "$BIN_DIR/godot" &&
    printf '#!/bin/bash\nexec "%s" "$@"\n' "$DEST/$BIN" | sudo tee "$BIN_DIR/godot" >/dev/null &&
    sudo chmod 755 "$BIN_DIR/godot" || return 1
    rm -rf "$(dirname "$FILE")"

    for OLD in "$OPT_DIR"/Godot_v*; do
        if [ -e "$OLD" ] && [ "$OLD" != "$DEST" ]; then sudo rm -rf "$OLD"; fi
    done
    # El zip no trae icono: se baja el oficial del repositorio (misma versión) y se instala en el
    # tema hicolor con el nombre "godot", que es lo que GNOME espera (SVG + PNG 256)
    local ICONS="$HOME/.local/share/icons/hicolor"
    mkdir -p "$ICONS/scalable/apps" "$ICONS/256x256/apps"
    if curl -fsSL -m 20 -o "$ICONS/scalable/apps/godot.svg" \
        "https://raw.githubusercontent.com/godotengine/godot/$(latest_godot)/misc/logo/icon.svg"; then
        command -v inkscape &>/dev/null &&
            inkscape "$ICONS/scalable/apps/godot.svg" -o "$ICONS/256x256/apps/godot.png" -w 256 -h 256 &>/dev/null
        ICON=godot
    else
        rm -f "$ICONS/scalable/apps/godot.svg"; ICON=""; warn "No se pudo bajar el icono de Godot"
    fi
    # Copia en el tema del sistema: la shell de GNOME recarga su caché sin cerrar sesión
    local SYS="${ICON_SYS_DIR:-/usr/share/icons/hicolor}"
    if [ "$ICON" = godot ]; then
        sudo install -Dm644 "$ICONS/scalable/apps/godot.svg" "$SYS/scalable/apps/godot.svg" &&
        { [ ! -f "$ICONS/256x256/apps/godot.png" ] ||
          sudo install -Dm644 "$ICONS/256x256/apps/godot.png" "$SYS/256x256/apps/godot.png"; } &&
        { sudo gtk-update-icon-cache -f -t "$SYS" 2>/dev/null || true; }
    fi
    write_desktop godot "Godot" "Development;IDE;" "$ICON" "Godot"
    # Godot Mono necesita el SDK de .NET para abrir o crear proyectos C#
    command -v dotnet &>/dev/null || install_dotnet || warn "Sin .NET SDK, Godot Mono no podrá abrir proyectos (opción 15)"
    success "Godot Mono instalado correctamente (C# requiere el SDK de .NET: opción 15)"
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
# Diversion Desktop: control de versiones en la nube para proyectos de juegos (archivos
# grandes, Unity y Unreal). .deb oficial: apt resuelve las dependencias. El .deb no se
# actualiza solo (sí el AppImage); "dotfiles update diversion" baja la versión nueva
install_diversion() {
    section "Diversion Desktop"
    if [ "$PKG_MANAGER" != "apt" ] || ! use_upstream; then
        warn "Diversion: descarga manual → https://app.diversion.dev/welcome"
        return 1
    fi

    local VER FILE ETAG SUM
    VER=$(latest_diversion)
    [ -n "$VER" ] || { error "No se pudo consultar la última versión de Diversion"; return 1; }
    FILE=$(download_url "$DIVERSION_DEB_URL" "Diversion-Desktop-$VER-amd64.deb") \
        || { error "No se pudo descargar Diversion"; return 1; }

    # El servidor publica el MD5 del archivo como ETag (si no es multiparte): se usa
    # para detectar descargas dañadas. No es una firma: la autenticidad la da HTTPS
    ETAG=$(curl -sIL -m 20 "$DIVERSION_DEB_URL" | tr -d '\r"' | sed -n 's/^etag: *//Ip' | head -1)
    if [[ "$ETAG" =~ ^[0-9a-f]{32}$ ]]; then
        SUM=$(md5sum "$FILE" | cut -d' ' -f1)
        [ "$SUM" = "$ETAG" ] || { error "La descarga no coincide con el servidor (dañada)"; return 1; }
        success "Descarga verificada contra el servidor"
    else
        warn "El servidor no publica un hash simple: la integridad la da solo HTTPS"
    fi

    sudo apt install -y "$FILE" \
        || { error "Diversion no se instaló (razón arriba)"; return 1; }
    rm -rf "$(dirname "$FILE")"
    success "Diversion Desktop $VER instalado. Ábrelo desde el menú y crea tu cuenta"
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
# Aseprite: guía para compilarlo a mano. El código fuente es oficial y es el mismo
# programa que se vende; la licencia (EULA §2g) permite compilarlo y modificarlo solo
# para uso personal y prohíbe redistribuirlo. Pasos de su INSTALL.md oficial
install_aseprite() {
    section "Aseprite — compilar a mano"
    local TAG
    TAG=$(latest_github_release aseprite/aseprite)
    warn "Licencia: solo para uso personal; no puedes redistribuir lo que compiles."
    echo ""
    echo -e "  ${BOLD}Última versión estable:${NC} ${TAG:-(no se pudo consultar)}"
    echo -e "  ${BOLD}Tarda unos 15-30 min y ocupa ~3 GB.${NC}"
    echo ""
    echo -e "  ${CYAN}1. Dependencias${NC} (Debian/Ubuntu):"
    echo "     sudo apt-get install -y g++ clang cmake ninja-build unzip libx11-dev \\"
    echo "       libxcursor-dev libxi-dev libxrandr-dev libgl1-mesa-dev libfontconfig1-dev"
    echo ""
    echo -e "  ${CYAN}2. Código fuente${NC} (con submódulos) en la versión estable:"
    echo "     git clone --recursive https://github.com/aseprite/aseprite.git ~/aseprite"
    echo "     cd ~/aseprite && git checkout ${TAG:-<versión>} && git submodule update --init --recursive"
    echo ""
    echo -e "  ${CYAN}3a. Compilar con su script oficial${NC} (te guía y descarga Skia):"
    echo "     cd ~/aseprite && ./build.sh"
    echo ""
    echo -e "  ${CYAN}3b. O compilar a mano${NC}"
    echo "     Skia precompilado (la versión exacta está en laf/misc/skia-tag.txt):"
    echo "       https://github.com/aseprite/skia/releases   → Skia-Linux-Release-x64.zip"
    echo "       mkdir -p ~/deps/skia && unzip Skia-Linux-Release-x64.zip -d ~/deps/skia"
    echo "     mkdir -p ~/aseprite/build && cd ~/aseprite/build"
    echo "     export CC=clang CXX=clang++"
    echo "     cmake -DCMAKE_BUILD_TYPE=RelWithDebInfo \\"
    echo "       -DCMAKE_CXX_FLAGS:STRING=-stdlib=libstdc++ \\"
    echo "       -DCMAKE_EXE_LINKER_FLAGS:STRING=-stdlib=libstdc++ \\"
    echo "       -DLAF_BACKEND=skia -DSKIA_DIR=\$HOME/deps/skia \\"
    echo "       -DSKIA_LIBRARY_DIR=\$HOME/deps/skia/out/Release-x64 \\"
    echo "       -DSKIA_LIBRARY=\$HOME/deps/skia/out/Release-x64/libskia.a -G Ninja .."
    echo "     ninja aseprite"
    echo ""
    echo -e "  ${CYAN}4. Ejecutar${NC}:  ~/aseprite/build/bin/aseprite"
    echo ""
    echo "  Guía oficial: https://github.com/aseprite/aseprite/blob/main/INSTALL.md"
    echo "  Si prefieres no compilar: https://www.aseprite.org/ · https://dacap.itch.io/aseprite"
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
    echo -e "  ${GREEN}10)${NC} Aseprite          — Guía para compilarlo a mano"
    echo -e "  ${GREEN}11)${NC} Unreal Engine     — Compilar desde el código fuente (horas, +150 GB)"
    echo -e "  ${GREEN}12)${NC} Diversion Desktop — Control de versiones en la nube para juegos"
    echo -e "  ${GREEN}13)${NC} Unity CLI         — Comando 'unity' para agentes y CI"
    echo -e "  ${GREEN}14)${NC} Godot plantillas  — Plantillas Mono para exportar juegos"
    echo -e "  ${GREEN}15)${NC} .NET SDK          — C# para Godot Mono, Unity y scripts"
    echo -e "  ${GREEN}16)${NC} Git LFS           — Assets pesados en git"
    echo -e "  ${GREEN}17)${NC} Pixelorama        — Pixel art libre (alternativa a Aseprite)"
    echo -e "  ${GREEN}18)${NC} Blockbench        — Modelado low-poly y voxel"
    echo -e "  ${GREEN}19)${NC} Material Maker    — Texturas procedurales"
    echo -e "  ${GREEN}20)${NC} MeshLab           — Limpiar y reducir mallas 3D"
    echo -e "  ${GREEN}21)${NC} Defold            — Motor 2D ligero"
    echo -e "  ${GREEN}22)${NC} Ren'Py            — Novelas visuales"
    echo -e "  ${GREEN}23)${NC} LMMS y LÖVE       — Música y juegos 2D en Lua (apt)"
    echo -e "  ${GREEN}24)${NC} OBS Studio        — Grabar y transmitir (Flatpak oficial)"
    echo -e "  ${GREEN} a)${NC} Todo              — Las automáticas (todas menos 9, 10 y 11)"
    echo -e "  ${RED} q)${NC} Volver al menú principal\n"
    read -rp "  Selección: " choice
}

# Unity CLI (comando "unity"): binario único en ~/.local/bin, lo instala el script oficial de
# Unity y se actualiza solo con "unity self-update". Sirve para que agentes CLI manejen Unity
install_unity_cli() {
    section "Unity CLI"
    local TMP
    TMP=$(mktemp -d) || return 1
    curl -fsSL https://unity.com/install.sh -o "$TMP/install.sh" \
        || { error "No se pudo descargar el instalador oficial"; rm -rf "$TMP"; return 1; }
    bash "$TMP/install.sh"; local RC=$?
    rm -rf "$TMP"
    [ $RC -eq 0 ] || { error "El instalador de Unity falló"; return 1; }
    export PATH="$HOME/.local/bin:$PATH"
    command -v unity &>/dev/null || { error "unity no quedó en el PATH"; return 1; }
    success "Unity CLI $(unity --version 2>/dev/null) instalado"
    setup_unity_agents
    log "Si instalas a mano otro agente después:  dotfiles agents   ·   Diagnóstico:  unity doctor"
}

install_godot_templates() {
    section "Plantillas de exportación de Godot (Mono)"
    use_upstream || { warn "Godot: plantillas → https://godotengine.org/download/linux"; return 1; }
    command -v unzip &>/dev/null || $PKG_INSTALL unzip
    local VER FILE WORK DIR
    VER=$(latest_godot)
    [ -n "$VER" ] || { error "No se pudo consultar la última versión de Godot"; return 1; }
    FILE=$(TMPDIR=/var/tmp download_github_asset godotengine/godot 'Godot_v[0-9.]+-stable_mono_export_templates\.tpz$') &&
    verify_github_asset godotengine/godot "$FILE" \
        || { error "Las plantillas no se instalaron (razón arriba)"; return 1; }
    DIR="$HOME/.local/share/godot/export_templates/${VER/-/.}.mono"   # 4.8-stable → 4.8.stable.mono
    WORK=$(mktemp -d -p /var/tmp dotfiles-XXXXXX) &&
    unzip -q "$FILE" -d "$WORK" &&
    mkdir -p "$(dirname "$DIR")" && rm -rf "$DIR" && mv "$WORK/templates" "$DIR" \
        || { error "No se pudieron instalar las plantillas"; return 1; }
    rm -rf "$WORK" "$(dirname "$FILE")"
    success "Plantillas de Godot $VER en $DIR"
}

# .NET SDK (última LTS): Godot Mono, Unity y scripts en C#. SHA512 oficial de Microsoft
install_dotnet() {
    section ".NET SDK"
    use_upstream || { warn ".NET: https://dotnet.microsoft.com/download"; return 1; }
    local INFO VER URL SUM FILE DEST OLD
    INFO=$(dotnet_latest)
    read -r VER URL SUM <<< "$INFO"
    [ -n "$VER" ] && [ -n "$SUM" ] || { error "No se pudo consultar la última versión de .NET"; return 1; }
    DEST="$OPT_DIR/dotnet-$VER"
    if [ ! -d "$DEST" ]; then
        FILE=$(mktemp -d -p /var/tmp dotfiles-XXXXXX)/dotnet.tar.gz
        log "Descargando .NET SDK $VER..."
        curl -fL --progress-bar -o "$FILE" "$URL" || return 1
        echo "$SUM  $FILE" | sha512sum -c --status \
            || { error "El SHA512 no coincide: descarga dañada o alterada"; return 1; }
        success "SHA512 verificado"
        sudo mkdir -p "$DEST" && sudo tar -xzf "$FILE" -C "$DEST" &&
        sudo chown -R root:root "$DEST" && sudo chmod -R a+rX "$DEST" \
            || { error "No se pudo extraer .NET"; return 1; }
        rm -rf "$(dirname "$FILE")"
    fi
    sudo ln -sfn "$DEST/dotnet" "$BIN_DIR/dotnet" || return 1
    # Registro oficial de la instalación: Godot, MSBuild y los apphost buscan hostfxr aquí
    local CONF="${DOTNET_CONF_DIR:-/etc/dotnet}"
    sudo mkdir -p "$CONF" && echo "$DEST" | sudo tee "$CONF/install_location" >/dev/null || return 1
    for OLD in "$OPT_DIR"/dotnet-*; do
        if [ -e "$OLD" ] && [ "$OLD" != "$DEST" ]; then sudo rm -rf "$OLD"; fi
    done
    success ".NET SDK $VER instalado ($(dotnet --version 2>/dev/null))"
}

install_gitlfs() {
    section "Git LFS"
    use_upstream || { warn "Git LFS: https://git-lfs.com"; return 1; }
    install_opt_archive git-lfs/git-lfs 'git-lfs-linux-amd64-v[0-9.]+\.tar\.gz$' git-lfs git-lfs \
        "Git LFS" "" "git-lfs-" "$(latest_gitlfs)" || return 1
    git lfs install --skip-repo >/dev/null && success "Git LFS $(git lfs version | cut -d' ' -f1 | cut -d/ -f2) activado para tu usuario"
}

install_pixelorama() {
    section "Pixelorama"
    use_upstream || { warn "Pixelorama: https://orama-interactive.itch.io/pixelorama"; return 1; }
    install_opt_archive Orama-Interactive/Pixelorama 'Pixelorama-Linux-64bit\.tar\.gz$' pixelorama \
        Pixelorama.x86_64 "Pixelorama" "Graphics;" "pixelorama-" "$(latest_pixelorama)" \
        && success "Pixelorama instalado correctamente"
}

install_blockbench() {
    section "Blockbench"
    use_upstream || { warn "Blockbench: https://www.blockbench.net/downloads"; return 1; }
    local FILE
    FILE=$(TMPDIR=/var/tmp download_github_asset JannisX11/blockbench 'Blockbench_[0-9.]+\.AppImage$') &&
    verify_github_asset JannisX11/blockbench "$FILE" &&
    install_appimage "$FILE" blockbench "Blockbench" "Graphics;3DGraphics;" "Blockbench_" \
        || { error "Blockbench no se instaló (razón arriba)"; return 1; }
    rm -rf "$(dirname "$FILE")"
    success "Blockbench instalado correctamente"
}

install_material_maker() {
    section "Material Maker"
    use_upstream || { warn "Material Maker: https://www.materialmaker.org"; return 1; }
    install_opt_archive RodZill4/material-maker 'material_maker_[0-9_]+_linux\.tar\.gz$' material-maker \
        material_maker.x86_64 "Material Maker" "Graphics;" "material-maker-" "$(latest_material_maker)" \
        && success "Material Maker instalado correctamente"
}

install_meshlab() {
    section "MeshLab"
    use_upstream || { warn "MeshLab: https://www.meshlab.net/#download"; return 1; }
    local FILE
    FILE=$(TMPDIR=/var/tmp download_github_asset cnr-isti-vclab/meshlab 'MeshLab[0-9.]+-linux_x86_64\.AppImage$') &&
    verify_github_asset cnr-isti-vclab/meshlab "$FILE" &&
    install_appimage "$FILE" meshlab "MeshLab" "Graphics;3DGraphics;" "MeshLab" \
        || { error "MeshLab no se instaló (razón arriba)"; return 1; }
    rm -rf "$(dirname "$FILE")"
    success "MeshLab instalado correctamente"
}

install_defold() {
    section "Defold"
    use_upstream || { warn "Defold: https://defold.com/download"; return 1; }
    install_opt_archive defold/defold 'Defold-x86_64-linux\.zip$' defold Defold "Defold" \
        "Development;IDE;" "defold-" "$(latest_defold)" && success "Defold instalado correctamente"
}

install_renpy() {
    section "Ren'Py"
    use_upstream || { warn "Ren'Py: https://www.renpy.org/latest.html"; return 1; }
    install_opt_archive renpy/renpy 'renpy-[0-9.]+-sdk\.tar\.bz2$' renpy renpy.sh "Ren'Py" \
        "Development;IDE;" "renpy-" "$(latest_renpy)" && success "Ren'Py instalado correctamente"
}

# LMMS (1.2.2) y LÖVE (11.5): las versiones de Debian coinciden con la última estable publicada
install_lmms_love() {
    section "LMMS y LÖVE"
    [ "$PKG_MANAGER" = apt ] || { warn "LMMS y LÖVE: solo implementado para apt"; return 1; }
    sudo apt install -y lmms love || return 1
    success "LMMS y LÖVE instalados (se actualizan con 'dotfiles update system')"
}

# OBS Studio: el Flatpak lo mantiene el propio proyecto OBS en Flathub (Debian trae la 30.x;
# el único .deb de GitHub es para Ubuntu 26.04). Comando "obs"
install_obs() {
    section "OBS Studio"
    command -v flatpak &>/dev/null || $PKG_INSTALL flatpak || return 1
    sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo &&
    sudo flatpak install -y flathub com.obsproject.Studio \
        || { error "OBS no se instaló (razón arriba)"; return 1; }
    mkdir -p "$HOME/.local/bin"
    printf '#!/bin/bash\nexec flatpak run com.obsproject.Studio "$@"\n' > "$HOME/.local/bin/obs"
    chmod 755 "$HOME/.local/bin/obs"
    success "OBS Studio $(flatpak_version com.obsproject.Studio) instalado"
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
    install_diversion
    install_unity_cli
    install_godot_templates
    install_dotnet
    install_gitlfs
    install_pixelorama
    install_blockbench
    install_material_maker
    install_meshlab
    install_defold
    install_renpy
    install_lmms_love
    install_obs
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
            12) install_diversion ;;
            13) install_unity_cli ;;
            14) install_godot_templates ;;
            15) install_dotnet ;;
            16) install_gitlfs ;;
            17) install_pixelorama ;;
            18) install_blockbench ;;
            19) install_material_maker ;;
            20) install_meshlab ;;
            21) install_defold ;;
            22) install_renpy ;;
            23) install_lmms_love ;;
            24) install_obs ;;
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
