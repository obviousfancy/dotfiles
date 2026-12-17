#!/bin/bash
# =============================================================================
# preflight.sh — Verificaciones y guía antes de instalar
#
# USO: importar con source desde install.sh o cualquier script
#   source "$(dirname "$0")/scripts/preflight.sh"
#
# Provee:
#   preflight_check   → muestra instrucciones y verifica requisitos mínimos
#   wait_for_file     → espera activamente hasta que el usuario descargue un archivo
# =============================================================================

source "$(dirname "${BASH_SOURCE[0]}")/detect-os.sh"

# =============================================================================
# ESPERA ACTIVA — responde tu pregunta 3
# =============================================================================
#
# Uso dentro de cualquier función de instalación:
#
#   INSTALLER=$(wait_for_file ~/Downloads "st-stm32cubeide_*.sh" "STM32CubeIDE")
#
# El script queda en loop revisando cada 5 segundos si el archivo apareció.
# El usuario puede descargar en el navegador mientras tanto.
# Cuando aparece, la función retorna la ruta del archivo.

wait_for_file() {
    local SEARCH_DIR="$1"
    local PATTERN="$2"
    local APP_NAME="$3"

    echo "" >&2
    echo -e "  ${YELLOW}⏳ Esperando descarga de ${BOLD}$APP_NAME${NC}${YELLOW}...${NC}" >&2
    echo -e "  Descarga el archivo y guárdalo en: ${CYAN}$SEARCH_DIR${NC}" >&2
    echo -e "  El script detectará automáticamente cuando aparezca." >&2
    echo -e "  Presiona ${RED}Ctrl+C${NC} para cancelar.\n" >&2

    local FOUND=""
    local DOTS=0

    while true; do
        FOUND=$(find "$SEARCH_DIR" -name "$PATTERN" 2>/dev/null | sort -V | tail -1)

        if [ -n "$FOUND" ]; then
            echo "" >&2
            success "Archivo detectado: $(basename "$FOUND")"
            echo "$FOUND"   # ← único echo sin >&2 — este es el return value
            return 0
        fi

        printf "\r  ${CYAN}Buscando%-*s${NC}" $((DOTS % 4 + 1)) "..." >&2
        DOTS=$((DOTS + 1))
        sleep 5
    done
}

extract() {
    local FILE="$1"
    local APP_NAME="$2"

    # Crear directorio temporal único para esta app
    # mktemp -d crea /tmp/algo-XXXXXX donde X son caracteres aleatorios
    local TMPDIR
    TMPDIR=$(mktemp -d -t "${APP_NAME}-XXXXXX")

    #log "Extrayendo $(basename "$FILE") en $TMPDIR..."
    echo "Extrayendo $(basename "$FILE")..." >&2
    case "$FILE" in
        *.zip)
            command -v unzip &>/dev/null || $PKG_INSTALL unzip >&2
            unzip -q "$FILE" -d "$TMPDIR"
            ;;
        *.tar.gz)
            tar -xzf "$FILE" -C "$TMPDIR"
            ;;
        *.tar.xz)
            tar -xJf "$FILE" -C "$TMPDIR"
            ;;
        *.tar.bz2)
            tar -xjf "$FILE" -C "$TMPDIR"
            ;;
        *.sh | *.run)
            # No se extrae — solo se prepara para ejecutar
            chmod +x "$FILE"
            # Retornar la ruta del archivo original, no del tmpdir
            echo "$FILE"
            return 0
            ;;
        *.deb)
            # No se extrae — dpkg lo instala directo
            echo "$FILE"
            return 0
            ;;
        *)
            error "Formato no reconocido: $(basename "$FILE")"
            rm -rf "$TMPDIR"
            return 1
            ;;
    esac

    # Retornar la ruta del directorio extraído
    # El caller usa esto para saber dónde trabajar
    echo "$TMPDIR"
}

# =============================================================================
# VERSIONES — consultar la última versión publicada antes de instalar
# =============================================================================
# Ambas funciones imprimen la versión, o nada si no se pudo consultar
# (curl muestra la razón del fallo en pantalla).

# En una instalación limpia de Debian curl no viene incluido
ensure_curl() {
    command -v curl &>/dev/null || $PKG_INSTALL curl >&2
}

# Última release estable de un repo de GitHub (ej: nvm-sh/nvm → v0.41.0)
# Usa la redirección de /releases/latest (no la API: no gasta su límite de 60/h)
# y guarda el resultado 1 hora en ~/.cache/dotfiles. DOTFILES_CACHE_TTL=0 la salta;
# sin red devuelve el último valor guardado
latest_github_release() {
    local FILE URL TAG TTL="${DOTFILES_CACHE_TTL:-3600}"
    FILE="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/${1//\//_}.tag"
    if [ -s "$FILE" ] && [ $(( $(date +%s) - $(stat -c %Y "$FILE") )) -lt "$TTL" ]; then
        cat "$FILE"; return
    fi
    ensure_curl
    URL=$(curl -fsI -m 15 -o /dev/null -w '%{redirect_url}' "https://github.com/$1/releases/latest")
    TAG=""
    [[ "$URL" == */releases/tag/* ]] && TAG=${URL##*/releases/tag/}
    if [ -n "$TAG" ]; then
        mkdir -p "$(dirname "$FILE")" && echo "$TAG" > "$FILE"
        echo "$TAG"
    elif [ -s "$FILE" ]; then
        cat "$FILE"
    fi
}

# Crea el comando "dotfiles" en ~/.local/bin (sin sudo)
# kicad-cli en el PATH para agentes y scripts: con el KiCad de Flatpak no existe como
# comando, así que se crea un envoltorio en ~/.local/bin (sin sudo). Si hay KiCad nativo no hace nada
link_kicad_cli() {
    local DEST="$HOME/.local/bin/kicad-cli"
    command -v flatpak &>/dev/null && flatpak info org.kicad.KiCad &>/dev/null || return 0
    # Un kicad-cli real (apt/PPA) tiene prioridad; el envoltorio propio se puede reescribir
    if [ -e /usr/bin/kicad-cli ] || [ -e /usr/local/bin/kicad-cli ]; then return 0; fi
    if [ -e "$DEST" ] && ! grep -q "flatpak run" "$DEST" 2>/dev/null; then return 0; fi
    mkdir -p "$HOME/.local/bin"
    cat > "$DEST" << 'WRAP'
#!/usr/bin/env bash
# Envoltorio: expone kicad-cli del Flatpak de KiCad en el PATH (dotfiles)
exec flatpak run --filesystem=/tmp --command=kicad-cli org.kicad.KiCad "$@"
WRAP
    chmod 755 "$DEST"
    success "kicad-cli disponible en $DEST (Flatpak de KiCad)"
}

# Conecta los agentes CLI instalados (Claude Code, Codex...) con Unity: plugin y skills
setup_unity_agents() {
    export PATH="$HOME/.local/bin:$PATH"
    command -v unity &>/dev/null || { warn "Unity CLI no está instalado: 'dotfiles game' → opción 13"; return 1; }
    log "Configurando agentes para Unity (unity setup all)..."
    # stdout lista cientos de skills; los errores (p. ej. un agente que no está instalado) sí se ven
    unity setup all --no-banner >/dev/null \
        || { warn "Algún agente no se configuró (lo normal si no lo tienes instalado); reintenta con 'dotfiles agents'"; return 1; }
    success "Agentes configurados para Unity"
}

# Todo lo que deja las herramientas listas para agentes; sirve tras instalar a mano
setup_agents() {
    local FAIL=0
    link_kicad_cli || FAIL=1
    if command -v unity &>/dev/null; then setup_unity_agents || FAIL=1
    else log "Unity CLI no instalado: se omite unity setup"; fi
    return $FAIL
}

link_dotfiles() {
    local ROOT
    ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
    mkdir -p "$HOME/.local/bin" &&
    ln -sfn "$ROOT/install.sh" "$HOME/.local/bin/dotfiles" || return 1
    success "Comando creado: ~/.local/bin/dotfiles"
    [[ ":$PATH:" == *":$HOME/.local/bin:"* ]] \
        || warn "~/.local/bin no está en tu PATH: añádelo a ~/.bashrc"
}

# ¿La versión $1 es más nueva que $2? Ignora la revisión del empaquetado (0.66.0-1 = 0.66.0)
version_gt() {
    [ -n "$1" ] && { [ -z "$2" ] || dpkg --compare-versions "${1%-*}" gt "${2%-*}"; }
}

# SolidCraft: versión instalada, la del repositorio apt y la última de GitHub.
# Deja el resultado en SC_CUR, SC_APT y SC_GH (vacío = no se pudo saber)
solidcraft_versions() {
    SC_CUR=$(dpkg-query -W -f='${Version}' solidcraft 2>/dev/null)
    SC_APT=$(LC_ALL=C apt-cache policy solidcraft 2>/dev/null | awk '/Candidate:/ {print $2}')
    [ "$SC_APT" = "(none)" ] && SC_APT=""
    SC_GH=$(latest_github_release tangency-labs/solidcraft)
    SC_GH=${SC_GH#v}
}

# Último tag estable de KiCad (descarta -rc y las X.99 de desarrollo)
latest_kicad_version() {
    ensure_curl
    curl -fsSL -m 15 "https://gitlab.com/api/v4/projects/kicad%2Fcode%2Fkicad/repository/tags?per_page=100&order_by=version" \
        | grep -oE '"name":"[0-9]+\.[0-9]+\.[0-9]+"' | cut -d '"' -f4 \
        | grep -vE '\.99\.' | sort -V | tail -1
}

# Permisos para usar puerto serie y programadores sin sudo
add_hardware_groups() {
    sudo usermod -aG dialout,plugdev "$USER"
    warn "Cierra sesión una vez para activar los permisos USB/serie"
}

# =============================================================================
# BINARIOS OFICIALES — cuando el paquete de la distro va atrasado
# =============================================================================
OPT_DIR="${OPT_DIR:-/opt/dotfiles}"        # aquí quedan los .tar.gz, una carpeta por versión
BIN_DIR="${BIN_DIR:-/usr/local/bin}"       # enlaces; tiene prioridad sobre /usr/bin

# Los binarios que se descargan son para PC de 64 bits con apt
use_upstream() {
    [ "$PKG_MANAGER" = "apt" ] && [ "$(uname -m)" = "x86_64" ]
}

# Descarga un archivo de la última release. Uso: <repo> <regex> → imprime la ruta
# Las descargas quedan en /tmp, que se limpia solo al reiniciar
download_github_asset() {
    ensure_curl
    local URL DIR
    URL=$(curl -fsSL -m 20 "https://api.github.com/repos/$1/releases/latest" \
        | grep '"browser_download_url"' | cut -d '"' -f4 | grep -E "$2" | head -1)
    if [ -z "$URL" ]; then
        error "No se encontró la descarga de $1"
        return 1
    fi
    DIR=$(mktemp -d -t dotfiles-XXXXXX)
    chmod 755 "$DIR"           # apt necesita poder leer el .deb
    log "Descargando $(basename "$URL")..."
    curl -fL --progress-bar -o "$DIR/$(basename "$URL")" "$URL" || return 1
    echo "$DIR/$(basename "$URL")"
}

# Compara el archivo con el SHA256 que publica GitHub. Uso: <repo> <archivo>
verify_github_asset() {
    local SUM
    SUM=$(curl -fsSL -m 20 "https://api.github.com/repos/$1/releases/latest" \
        | awk -F'"' -v n="$(basename "$2")" \
            '$2=="name" {cur=$4} $2=="digest" && cur==n {print $4; exit}')
    if [ -z "$SUM" ]; then
        error "GitHub no publicó el SHA256 de $(basename "$2")"
        return 1
    fi
    echo "${SUM#sha256:}  $2" | sha256sum -c --status \
        || { error "El SHA256 no coincide: descarga dañada o alterada"; return 1; }
    success "SHA256 verificado"
}

# Extrae en $OPT_DIR/<nombre del archivo> e imprime esa carpeta
install_tarball() {
    local DEST TMP
    DEST="$OPT_DIR/$(basename "$1" .tar.gz)"
    if [ ! -d "$DEST" ]; then
        TMP=$(mktemp -d -t dotfiles-XXXXXX)
        tar -xzf "$1" -C "$TMP" &&
        chmod 755 "$TMP" &&
        sudo mkdir -p "$OPT_DIR" &&
        sudo mv "$TMP" "$DEST" &&
        sudo chown -R root:root "$DEST" || return 1
    fi
    echo "$DEST"
}

# Descarga una URL a una carpeta temporal en /var/tmp (/tmp suele estar en RAM)
# e imprime la ruta. Uso: download_url <url> [nombre de archivo]
download_url() {
    ensure_curl
    local DIR OUT
    DIR=$(mktemp -d -p /var/tmp dotfiles-XXXXXX) && chmod 755 "$DIR" || return 1
    OUT="$DIR/${2:-$(basename "$1")}"
    log "Descargando $(basename "$OUT")..."
    curl -fL --progress-bar -o "$OUT" "$1" || return 1
    echo "$OUT"
}

# Acceso directo en el menú de aplicaciones. Uso: write_desktop <comando> <nombre> <categorías> [icono]
write_desktop() {
    mkdir -p ~/.local/share/applications
    cat > ~/.local/share/applications/$1.desktop << DESK
[Desktop Entry]
Type=Application
Name=$2
Exec=$BIN_DIR/$1 %F
Icon=${4:-applications-development}
Terminal=false
Categories=$3
${5:+StartupWMClass=$5}
DESK
    update-desktop-database ~/.local/share/applications 2>/dev/null || true
}

# Extrae un AppImage en $OPT_DIR (sin FUSE), lo enlaza como comando y borra las
# versiones anteriores. Uso: install_appimage <archivo> <comando> <nombre> <categorías> <prefijo>
install_appimage() {
    local FILE="$1" CMD="$2" LABEL="$3" CATS="$4" PREFIX="$5" DEST WORK ICON OLD
    DEST="$OPT_DIR/$(basename "$FILE" .AppImage)"
    if [ ! -d "$DEST" ]; then
        log "Extrayendo $(basename "$FILE")..."
        WORK=$(mktemp -d -p /var/tmp dotfiles-XXXXXX) &&
        chmod +x "$FILE" &&
        ( cd "$WORK" && "$FILE" --appimage-extract >/dev/null ) &&
        chmod 755 "$WORK/squashfs-root" &&
        sudo mkdir -p "$OPT_DIR" &&
        sudo mv "$WORK/squashfs-root" "$DEST" \
            || { error "No se pudo extraer $(basename "$FILE")"; return 1; }
        rm -rf "$WORK"
    fi
    # Lanzador en vez de enlace: algunos AppRun calculan su carpeta con dirname $0
    # y no arrancan si se llaman a través de un enlace simbólico
    sudo chown -R root:root "$DEST" && sudo chmod -R a+rX "$DEST" &&
    sudo rm -f "$BIN_DIR/$CMD" &&
    printf '#!/bin/bash\nexec "%s" "$@"\n' "$DEST/AppRun" | sudo tee "$BIN_DIR/$CMD" >/dev/null &&
    sudo chmod 755 "$BIN_DIR/$CMD" || return 1
    for OLD in "$OPT_DIR/$PREFIX"*; do
        if [ -e "$OLD" ] && [ "$OLD" != "$DEST" ]; then sudo rm -rf "$OLD"; fi
    done
    ICON=$(find "$DEST" -maxdepth 1 \( -name '*.svg' -o -name '*.png' \) ! -name 'launch-error*' | head -1)
    write_desktop "$CMD" "$LABEL" "$CATS" "$ICON"
}

# Versión instalada de algo enlazado a $OPT_DIR, sacada del nombre de su carpeta.
# Uso: opt_installed <comando> <expresión sed>   (no imprime nada si no está)
opt_installed() {
    local T F="$BIN_DIR/$1"
    if [ -L "$F" ]; then T=$(readlink "$F")                                   # enlace
    elif [ -f "$F" ]; then T=$(sed -n 's/^exec "\(.*\)" "\$@"$/\1/p' "$F")    # lanzador
    fi
    [[ "$T" == "$OPT_DIR"/* ]] || return 0
    T=${T#"$OPT_DIR"/}; T=${T%%/*}
    sed -E "$2" <<< "$T"
}

# Repositorio privado de Epic: solo se ve con la cuenta de GitHub vinculada a Epic
UNREAL_REPO="git@github.com:EpicGames/UnrealEngine.git"
UNREAL_ROOT="$HOME/UnrealEngine-src"

# Última etiqueta estable (ej: 5.6.1-release). Vacío si no hay acceso
latest_unreal() {
    GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10" GIT_TERMINAL_PROMPT=0 \
        git ls-remote --tags --refs "$UNREAL_REPO" 2>/dev/null \
        | awk -F/ '{print $3}' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+-release$' | sort -V | tail -1
}

# Diversion Desktop: la URL de descarga responde con un archivo cuyo nombre trae la
# versión (Diversion-Desktop-0.12.0-amd64.deb), así que se lee de la cabecera, sin bajarlo
DIVERSION_DEB_URL="https://dl.diversion.dev/linux/deb/x64"
latest_diversion() {
    ensure_curl
    curl -sIL -m 20 "$DIVERSION_DEB_URL" | tr -d '\r' \
        | sed -n 's/^content-disposition:.*Diversion-Desktop-\([0-9.]*\)-amd64\.deb.*/\1/Ip' | head -1
}

# Flatpak: versión instalada de una app (vacío si no está). LC_ALL=C: la salida sale traducida
flatpak_version() {
    command -v flatpak &>/dev/null || return 0
    LC_ALL=C flatpak info "$1" 2>/dev/null | awk -F': *' '/^[[:space:]]*Version:/ {print $2; exit}'
}
# Última versión publicada en Flathub de una app (ej: org.octave.Octave → 11.3.0)
latest_flathub() {
    ensure_curl
    curl -fsSL -m 20 "https://flathub.org/api/v2/appstream/$1" 2>/dev/null \
        | grep -o '"releases":\[{[^}]*}' | grep -o '"version":"[^"]*"' | head -1 | cut -d '"' -f4
}

# Última versión publicada (imprimen solo el número)
latest_godot()  { latest_github_release godotengine/godot; }
latest_tiled()  { latest_github_release mapeditor/tiled | sed 's/^v//'; }
latest_ldtk()   { latest_github_release deepnight/ldtk | sed 's/^v//'; }
latest_krita() {
    ensure_curl
    curl -fsSL -m 20 https://download.kde.org/stable/krita/ \
        | grep -oE 'href="[0-9]+(\.[0-9]+){2,3}/"' | grep -oE '[0-9]+(\.[0-9]+){2,3}' \
        | sort -uV | tail -1
}
latest_blender() {
    ensure_curl
    local SERIES
    SERIES=$(curl -fsSL -m 20 https://download.blender.org/release/ \
        | grep -oE 'Blender[0-9]+\.[0-9]+' | sort -uV | tail -1) || return 1
    curl -fsSL -m 20 "https://download.blender.org/release/$SERIES/" \
        | grep -oE 'blender-[0-9]+\.[0-9]+\.[0-9]+-linux-x64\.tar\.xz' | sort -uV | tail -1 \
        | sed -E 's/^blender-([0-9.]+)-linux.*/\1/'
}

latest_pixelorama()    { latest_github_release Orama-Interactive/Pixelorama | sed 's/^v//'; }
latest_blockbench()    { latest_github_release JannisX11/blockbench | sed 's/^v//'; }
latest_material_maker() { latest_github_release RodZill4/material-maker; }
latest_meshlab()       { latest_github_release cnr-isti-vclab/meshlab | sed 's/^MeshLab-//'; }
latest_defold()        { latest_github_release defold/defold; }
latest_renpy()         { latest_github_release renpy/renpy | sed -E 's/^([0-9]+\.[0-9]+\.[0-9]+).*/\1/'; }
latest_gitlfs()        { latest_github_release git-lfs/git-lfs | sed 's/^v//'; }

# .NET SDK: la última LTS activa según los metadatos oficiales de Microsoft.
# Imprime "versión URL SHA512" (Microsoft publica el SHA512 de cada archivo)
dotnet_latest() {
    python3 -I - << 'PY' 2>/dev/null
import json, urllib.request as u
g = lambda x: json.load(u.urlopen(x, timeout=20))
idx = g("https://builds.dotnet.microsoft.com/dotnet/release-metadata/releases-index.json")["releases-index"]
ch = [c for c in idx if c["release-type"] == "lts" and c["support-phase"] == "active"]
ch.sort(key=lambda c: [int(x) for x in c["channel-version"].split(".")])
sdk = g(ch[-1]["releases.json"])["releases"][0]["sdk"]
f = [x for x in sdk["files"] if x["name"] == "dotnet-sdk-linux-x64.tar.gz"][0]
print(sdk["version"], f["url"], f["hash"])
PY
}
latest_dotnet() { dotnet_latest | cut -d' ' -f1; }

# Descarga un asset de GitHub, verifica su SHA256, lo extrae (zip, tar.gz o tar.bz2) en
# $OPT_DIR/<PREFIJO><VERSIÓN> y crea el lanzador en $BIN_DIR. Quita las versiones viejas.
# Uso: install_opt_archive REPO REGEX_ASSET COMANDO BINARIO_RELATIVO ETIQUETA CATEGORIAS PREFIJO VERSION
install_opt_archive() {
    local REPO="$1" REGEX="$2" CMD="$3" BINREL="$4" LABEL="$5" CATS="$6" PREFIX="$7" VER="$8"
    local FILE DEST WORK TOP OLD
    [ -n "$VER" ] || { error "No se pudo consultar la última versión de $LABEL"; return 1; }
    FILE=$(TMPDIR=/var/tmp download_github_asset "$REPO" "$REGEX") &&
    verify_github_asset "$REPO" "$FILE" || { error "$LABEL no se instaló (razón arriba)"; return 1; }
    DEST="$OPT_DIR/$PREFIX$VER"
    if [ ! -d "$DEST" ]; then
        WORK=$(mktemp -d -p /var/tmp dotfiles-XXXXXX) || return 1
        case "$FILE" in
            *.zip)     command -v unzip &>/dev/null || $PKG_INSTALL unzip
                       unzip -q "$FILE" -d "$WORK" ;;
            *.tar.bz2) tar -xjf "$FILE" -C "$WORK" ;;
            *)         tar -xzf "$FILE" -C "$WORK" ;;
        esac || { error "No se pudo extraer $LABEL"; return 1; }
        # Si el archivo trae una sola carpeta, esa es la raíz de la instalación
        TOP=$(find "$WORK" -mindepth 1 -maxdepth 1)
        [ "$(wc -l <<< "$TOP")" -eq 1 ] && [ -d "$TOP" ] || TOP="$WORK"
        chmod 755 "$TOP" &&
        sudo mkdir -p "$OPT_DIR" &&
        sudo mv "$TOP" "$DEST" || { error "No se pudo mover $LABEL a $OPT_DIR"; return 1; }
        rm -rf "$WORK"
    fi
    sudo chown -R root:root "$DEST" && sudo chmod -R a+rX "$DEST" &&
    sudo chmod 755 "$DEST/$BINREL" &&
    sudo rm -f "$BIN_DIR/$CMD" &&
    printf '#!/bin/bash\nexec "%s" "$@"\n' "$DEST/$BINREL" | sudo tee "$BIN_DIR/$CMD" >/dev/null &&
    sudo chmod 755 "$BIN_DIR/$CMD" || return 1
    for OLD in "$OPT_DIR/$PREFIX"*; do
        if [ -e "$OLD" ] && [ "$OLD" != "$DEST" ]; then sudo rm -rf "$OLD"; fi
    done
    if [ -n "$CATS" ]; then      # icono: el primer png/svg que se llame icon* o logo* dentro de la carpeta
        write_desktop "$CMD" "$LABEL" "$CATS" \
            "$(find "$DEST" -maxdepth 3 \( -iname 'icon*.png' -o -iname 'icon*.svg' -o -iname 'logo*.png' -o -iname 'logo*.svg' \) 2>/dev/null | head -1)"
    fi
    rm -rf "$(dirname "$FILE")"
}

# arduino-cli incluido en Arduino IDE, usando la misma configuración que el IDE
arduino_cli() {
    /opt/arduino-ide/resources/app/lib/backend/resources/arduino-cli \
        --config-file "$HOME/.arduinoIDE/arduino-cli.yaml" "$@"
}

post_install() {
    section "Post-instalación"
    link_dotfiles
    log "Consolidando permisos de grupo..."

    sudo usermod -aG docker    "$USER" 2>/dev/null
    sudo usermod -aG dialout   "$USER" 2>/dev/null
    sudo usermod -aG plugdev   "$USER" 2>/dev/null
    sudo usermod -aG wireshark "$USER" 2>/dev/null

    echo ""
    success "Instalación completada."
    warn "Cierra sesión UNA VEZ para activar todos los permisos USB y de grupo."
    warn "Después de eso todo funcionará sin sudo."
    echo ""
    section "Verificaciones pendientes"
    log "Ejecuta estos comandos en una terminal nueva para verificar:"
    echo ""
    echo -e "  ${CYAN}pdflatex --version${NC}     — verificar LaTeX"
    echo -e "  ${CYAN}arm-none-eabi-gcc --version${NC} — verificar ARM GCC"
    echo -e "  ${CYAN}docker run hello-world${NC} — verificar Docker"
    echo -e "  ${CYAN}arduino-ide${NC}            — verificar Arduino IDE"
    echo -e "  ${CYAN}kicad${NC}                  — verificar KiCad"
    echo -e "  ${CYAN}dotfiles check${NC}         — ver si hay actualizaciones"
    echo ""
}
# =============================================================================
# PREFLIGHT CHECK — responde tu pregunta 2
# =============================================================================
#
# Muestra instrucciones antes de empezar y verifica requisitos mínimos.
# Se llama desde install.sh antes de mostrar el menú principal.

preflight_check() {
    clear
    echo -e "${BOLD}${BLUE}"
    echo "  ╔══════════════════════════════════════════════════╗"
    echo "  ║     Dotfiles —  Linux Embedded Environment       ║"
    echo "  ║     by Obviousfancy · UNIT Electronics           ║"
    echo "  ╚══════════════════════════════════════════════════╝"
    echo -e "${NC}"

    print_os_info

    section "Antes de empezar — lee esto"

    echo -e "  ${BOLD}Algunas herramientas requieren descarga manual${NC}"
    echo -e "  porque necesitan cuenta o licencia del fabricante."
    echo -e "  Descárgalas ANTES de ejecutar los scripts:"
    echo ""
    echo -e "  ${YELLOW}┌─ Descargas manuales necesarias ──────────────────────┐${NC}"
    echo -e "  ${YELLOW}│${NC}                                                      ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}  ${CYAN}STM32CubeIDE${NC} (.zip)                                ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}  → st.com/en/development-tools/stm32cubeide.html     ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}                                                      ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}  ${CYAN}MATLAB${NC} (.zip)                                       ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}  → mathworks.com/downloads                           ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}                                                      ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}  ${CYAN}Vivado${NC} (.sh)                                        ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}  → xilinx.com/support/download.html                 ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}                                                      ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}  ${CYAN}JetBrains Toolbox${NC} (.tar.gz)                         ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}  → jetbrains.com/toolbox-app                        ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}                                                      ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}  ${GREEN}Guarda todos los archivos en ~/Downloads${NC}            ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}  ${GREEN}Los scripts los detectan automáticamente${NC}            ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}│${NC}                                                      ${YELLOW}│${NC}"
    echo -e "  ${YELLOW}└──────────────────────────────────────────────────────┘${NC}"
    echo ""
    echo -e "  ${GREEN}Las demás herramientas (KiCad, ARM GCC, Docker, etc.)${NC}"
    echo -e "  ${GREEN}se instalan automáticamente — no necesitas hacer nada.${NC}"
    echo ""

    read -rp "  Presiona Enter cuando estés listo para continuar..." _
    echo ""
}
