#!/bin/bash
# =============================================================================
# check-updates.sh — Dice qué hay de nuevo, sin instalar nada
# Solo revisa lo que ya tienes instalado. Uso: dotfiles check
# =============================================================================

SELF_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
source "$SELF_DIR/preflight.sh"
source "$SELF_DIR/versions.sh"
source "$SELF_DIR/tools.sh"

UPDATES=0
NAMES=()            # herramientas con novedades, para la notificación
NOTIFY=0

# Opciones: --notify (silencioso, avisa con notificación) y --fresh (sin caché)
ARGS=()
for A in "$@"; do
    case "$A" in
        --notify) NOTIFY=1 ;;
        --fresh)  export DOTFILES_CACHE_TTL=0 ;;
        *)        ARGS+=("$A") ;;
    esac
done
set -- "${ARGS[@]}"

ok()  { printf "  ${GREEN}✓${NC} %-18s %s\n" "$1" "$2"; }
new() { printf "  ${YELLOW}↑${NC} %-18s %s ${YELLOW}→${NC} %s\n" "$1" "$2" "$3"; UPDATES=$((UPDATES + 1)); NAMES+=("$1"); }
bad() { printf "  ${RED}?${NC} %-18s %s\n" "$1" "no se pudo consultar"; }

# <nombre> <instalada> <última>
compare() {
    if [ -z "$3" ]; then bad "$1"
    elif [ "${2#v}" = "${3#v}" ]; then ok "$1" "$2"
    else new "$1" "$2" "$3"; fi
}

# Binarios en /opt/dotfiles enlazados desde /usr/local/bin
check_tarball() {
    local LINK="$1" REPO="$2" REGEX="$3" CUR NAME
    CUR=$(readlink "$LINK") && [[ "$CUR" == "$OPT_DIR"/* ]] || return 0
    CUR=${CUR#"$OPT_DIR"/}; CUR=${CUR%%/*}
    NAME=$(curl -fsSL -m 20 "https://api.github.com/repos/$REPO/releases/latest" \
        | grep '"browser_download_url"' | cut -d '"' -f4 | grep -E "$REGEX" | head -1)
    [ -n "$NAME" ] && NAME=$(basename "$NAME" .tar.gz)
    compare "$(basename "$LINK")" "$CUR" "$NAME"
}

check_deb() {
    local CUR
    CUR=$(dpkg-query -W -f='${Version}' "$1" 2>/dev/null) || return 0
    [ -n "$CUR" ] || return 0
    local LATEST
    LATEST=$(latest_github_release "$2")
    # La revisión de Debian (1.9.0-1) no es parte de la versión del proyecto
    if [ -n "$LATEST" ] && ! dpkg --compare-versions "$CUR" lt "${LATEST#v}"; then
        ok "$1" "$CUR"
    else
        compare "$1" "$CUR" "$LATEST"
    fi
}

check_freecad() {
    local CUR
    CUR=$(readlink "$BIN_DIR/freecad") && [[ "$CUR" == "$OPT_DIR"/FreeCAD_* ]] || return 0
    CUR=${CUR#"$OPT_DIR"/FreeCAD_}; CUR=${CUR%%-*}
    compare FreeCAD "$CUR" "$(latest_github_release FreeCAD/FreeCAD)"
}

# Compara con lo que ofrece su repositorio (según la última "apt update")
check_solidcraft() {
    solidcraft_versions
    [ -n "$SC_CUR" ] || return 0
    if [ -z "$SC_GH" ] && [ -z "$SC_APT" ]; then bad SolidCraft; return; fi

    if version_gt "$SC_GH" "$SC_CUR" || version_gt "$SC_APT" "$SC_CUR"; then
        new SolidCraft "$SC_CUR" "${SC_GH:-$SC_APT}"
    else
        ok SolidCraft "$SC_CUR"
    fi
    printf "      apt: %s · GitHub: %s\n" "${SC_APT:-?}" "${SC_GH:-?}"
    # GitHub va por delante: el repositorio apt todavía no publicó esa versión
    if version_gt "$SC_GH" "$SC_APT"; then
        warn "      El repositorio apt va atrasado: 'dotfiles update solidcraft' instala el .deb de GitHub"
    fi
}

check_arduino() {
    local PKG=/opt/arduino-ide/resources/app/package.json
    [ -f "$PKG" ] || return 0
    compare "Arduino IDE" "$(grep -m1 '"version"' "$PKG" | cut -d '"' -f4)" \
        "$(latest_github_release arduino/arduino-ide)"
}

check_octave() {
    local CUR
    CUR=$(flatpak_version org.octave.Octave)
    [ -n "$CUR" ] || return 0
    compare Octave "$CUR" "$(latest_flathub org.octave.Octave)"
}

check_obs() {
    local CUR
    CUR=$(flatpak_version com.obsproject.Studio)
    [ -n "$CUR" ] || return 0
    compare "OBS Studio" "$CUR" "$(latest_flathub com.obsproject.Studio)"
}

latest_candle() { latest_github_release Denvi/Candle | sed 's/^v//'; }
check_candle() {
    local LATEST DEB
    LATEST=$(latest_github_release Denvi/Candle | sed 's/^v//')
    DEB=$(dpkg-query -W -f='${Version}' candle 2>/dev/null)
    # El .deb oficial no arranca en Debian 13 (glibc): se debe reemplazar por la versión compilada
    if [ -n "$DEB" ]; then new Candle "$DEB (.deb)" "$LATEST (compilado)"; return; fi
    check_opt Candle candle 's/^candle-//' latest_candle
}

check_kicad() {
    local CUR
    CUR=$(dpkg-query -W -f='${Version}' kicad 2>/dev/null | grep -oE '^[0-9]+\.[0-9]+\.[0-9]+')
    [ -n "$CUR" ] || CUR=$(flatpak_version org.kicad.KiCad)      # instalado desde Flathub
    [ -n "$CUR" ] || return 0
    compare KiCad "$CUR" "$(latest_kicad_version)"
}

# SDKs: se instalan una carpeta por versión; cuenta la más nueva que tengas
check_sdk() {
    local NAME="$1" GLOB="$2" REPO="$3" CUR
    CUR=$(ls -d $GLOB 2>/dev/null | sort -V | tail -1)
    [ -n "$CUR" ] || return 0
    compare "$NAME" "$(basename "$CUR" | sed -E 's/^(esp-idf|pico-sdk)-//')" "$(latest_github_release "$REPO")"
}

check_openocd_pico() {
    [ -f "$BIN_DIR/openocd-pico" ] || return 0
    local LATEST
    LATEST=$(latest_github_release raspberrypi/pico-sdk-tools)
    if [ -z "$LATEST" ]; then bad openocd-pico
    elif grep -qF "openocd-pico-$LATEST/" "$BIN_DIR/openocd-pico"; then ok openocd-pico "$LATEST"
    else new openocd-pico "anterior" "$LATEST"; fi
}

# El propio repo de dotfiles: ¿hay commits nuevos en el remoto?
check_dotfiles() {
    local DIR N
    DIR="$(cd "$SELF_DIR/.." && pwd)"
    git -C "$DIR" rev-parse --git-dir &>/dev/null || return 0
    # Sin preguntas: en el temporizador no hay nadie para contestar
    GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10" \
        git -C "$DIR" fetch --quiet 2>/dev/null || { bad dotfiles; return; }
    N=$(git -C "$DIR" rev-list --count 'HEAD..@{u}' 2>/dev/null) || return 0
    if [ "$N" -gt 0 ]; then
        new dotfiles "$(git -C "$DIR" rev-parse --short HEAD)" "$N commits nuevos"
    else
        ok dotfiles "$(git -C "$DIR" rev-parse --short HEAD)"
    fi
}

check_system() {
    [ "$PKG_MANAGER" = "apt" ] || return 0
    local N
    N=$(LC_ALL=C apt list --upgradable 2>/dev/null | grep -c upgradable)
    if [ "$N" -gt 0 ]; then
        printf "  ${YELLOW}↑${NC} %-18s %s paquetes pendientes\n" "apt" "$N"
        UPDATES=$((UPDATES + 1)); NAMES+=(apt)
    else
        ok apt "al día (según la última 'apt update')"
    fi
    if command -v flatpak &>/dev/null; then
        N=$(flatpak remote-ls --updates 2>/dev/null | wc -l)
        if [ "$N" -gt 0 ]; then
            printf "  ${YELLOW}↑${NC} %-18s %s pendientes\n" "flatpak" "$N"
            UPDATES=$((UPDATES + 1)); NAMES+=(flatpak)
        else
            ok flatpak "al día"
        fi
    fi
}

check_arm_gcc()  { check_tarball "$BIN_DIR/arm-none-eabi-gcc" xpack-dev-tools/arm-none-eabi-gcc-xpack 'linux-x64\.tar\.gz$'; }
check_picotool() { check_tarball "$BIN_DIR/picotool" raspberrypi/pico-sdk-tools 'picotool-[0-9.]+-x86_64-lin\.tar\.gz$'; }
check_stlink()   { check_deb stlink stlink-org/stlink; }
check_bat()      { check_deb bat sharkdp/bat; }
check_esp_idf()  { check_sdk "ESP-IDF" "$HOME/esp/esp-idf-v*" espressif/esp-idf; }
check_pico_sdk() { check_sdk "Pico SDK" "$HOME/pico/pico-sdk-*" raspberrypi/pico-sdk; }

# Herramientas en /opt/dotfiles: <nombre> <comando> <sed de la carpeta> <función de última versión>
check_opt() {
    local CUR
    CUR=$(opt_installed "$2" "$3")
    [ -n "$CUR" ] || return 0
    compare "$1" "$CUR" "$($4)"
}
check_godot()   { check_opt Godot   godot   's/^Godot_v([0-9.]+-stable).*/\1/'      latest_godot; }
check_blender() { check_opt Blender blender 's/^blender-([0-9.]+)-.*/\1/'      latest_blender; }
check_krita()   { check_opt Krita   krita   's/^krita-([0-9.]+)-.*/\1/'        latest_krita; }
check_godot_templates() {
    local CUR
    CUR=$(ls "$HOME/.local/share/godot/export_templates" 2>/dev/null | sort -V | tail -1)
    [ -n "$CUR" ] || return 0
    compare "Plantillas de Godot" "$(sed 's/\.mono$//; s/\.stable/-stable/' <<< "$CUR")" "$(latest_godot)"
}
check_dotnet()      { check_opt ".NET SDK"     dotnet         's/^dotnet-//'             latest_dotnet; }
check_git_lfs()     { check_opt "Git LFS"      git-lfs        's/^git-lfs-//'            latest_gitlfs; }
check_pixelorama()  { check_opt Pixelorama     pixelorama     's/^pixelorama-//'         latest_pixelorama; }
check_blockbench()  { check_opt Blockbench     blockbench     's/^Blockbench_//'         latest_blockbench; }
check_material_maker() { check_opt "Material Maker" material-maker 's/^material-maker-//' latest_material_maker; }
check_meshlab()     { check_opt MeshLab        meshlab        's/^MeshLab([0-9.]+)-.*/\1/' latest_meshlab; }
check_defold()      { check_opt Defold         defold         's/^defold-//'             latest_defold; }
check_renpy()       { check_opt "Ren'Py"       renpy          's/^renpy-//'              latest_renpy; }
check_tiled()   { check_opt Tiled   tiled   's/^Tiled-([0-9.]+)_.*/\1/'        latest_tiled; }
check_ldtk()    { check_opt LDtk    ldtk    's/^LDtk-//'                       latest_ldtk; }

# Unreal compilado desde el código fuente en ~/UnrealEngine-src/UnrealEngine-<etiqueta>
check_unreal() {
    local CUR LATEST
    CUR=$(ls -d "$UNREAL_ROOT"/UnrealEngine-*-release 2>/dev/null | sort -V | tail -1)
    [ -n "$CUR" ] || return 0
    CUR=${CUR##*/UnrealEngine-}
    LATEST=$(latest_unreal)
    compare "Unreal Engine" "$CUR" "$LATEST"
    [ -n "$LATEST" ] && [ "$CUR" != "$LATEST" ] \
        && warn "      Es una compilación nueva de horas: 'dotfiles game', opción 11"
    return 0
}

# Diversion Desktop: .deb oficial; no se actualiza solo, hay que bajar el nuevo
check_diversion() {
    local CUR
    CUR=$(dpkg-query -W -f='${Version}' diversiondesktop 2>/dev/null) || return 0
    [ -n "$CUR" ] || return 0
    compare "Diversion Desktop" "${CUR%%-*}" "$(latest_diversion)"
}

# Unity CLI: "unity self-update --check" consulta a Unity (no usa la API de GitHub)
check_unity_cli() {
    local OUT CUR LATEST
    command -v unity &>/dev/null || return 0
    OUT=$(unity self-update --check --json --no-banner 2>/dev/null)
    CUR=$(sed -n 's/.*"currentVersion": *"\([^"]*\)".*/\1/p' <<<"$OUT" | head -1)
    LATEST=$(sed -n 's/.*"latestVersion": *"\([^"]*\)".*/\1/p' <<<"$OUT" | head -1)
    [ -n "$CUR" ] || { bad "Unity CLI"; return 0; }
    compare "Unity CLI" "$CUR" "$LATEST"
}

# Steam se instala con el .deb de Valve, que agrega su repositorio apt
check_steam() {
    local CUR APT
    CUR=$(dpkg-query -W -f='${Version}' steam-launcher 2>/dev/null) || return 0
    [ -n "$CUR" ] || return 0
    APT=$(LC_ALL=C apt-cache policy steam-launcher 2>/dev/null | awk '/Candidate:/ {print $2}')
    if [ -z "$APT" ] || [ "$APT" = "(none)" ]; then bad Steam
    elif dpkg --compare-versions "$APT" gt "$CUR"; then new Steam "$CUR" "$APT"
    else ok Steam "$CUR"; fi
}

# El repositorio apt de Unity es la única fuente: se compara contra su candidato
check_unityhub() {
    local CUR APT
    CUR=$(dpkg-query -W -f='${Version}' unityhub 2>/dev/null) || return 0
    [ -n "$CUR" ] || return 0
    APT=$(LC_ALL=C apt-cache policy unityhub 2>/dev/null | awk '/Candidate:/ {print $2}')
    if [ -z "$APT" ] || [ "$APT" = "(none)" ]; then bad "Unity Hub"
    elif version_gt "$APT" "$CUR"; then new "Unity Hub" "$CUR" "$APT"
    else ok "Unity Hub" "$CUR"; fi
}

# Nombres que acepta "dotfiles check <nombre>" (los de TOOLS_CHECK). Devuelve 2 si no existe
run_check() {
    local NAME="$1"
    [ "$NAME" = self ] && NAME=dotfiles
    tool_in "$TOOLS_CHECK" "$NAME" || return 2
    # Las descargas de /opt solo existen en PC de 64 bits con apt
    tool_in "$TOOLS_UPSTREAM" "$NAME" && ! use_upstream && return 0
    "$(tool_fn check "$NAME")"
    return 0
}

main() {
    check_not_root
    if [ "$NOTIFY" -eq 1 ]; then
        ping -c1 -q -W3 8.8.8.8 &>/dev/null || exit 0     # sin red: callado
    else
        check_internet
    fi
    ensure_curl

    local T
    if [ $# -gt 0 ]; then
        # Una o varias herramientas: dotfiles check freecad
        for T in "$@"; do
            run_check "$T"
            if [ $? -eq 2 ]; then
                warn "'$T' no tiene verificación individual"
                exit 2
            fi
        done
    else
        section "Versiones instaladas vs. últimas publicadas"
        for T in $TOOLS_CHECK; do run_check "$T"; done
    fi

    echo ""
    if [ "$UPDATES" -eq 0 ]; then
        success "Todo está al día"
    else
        warn "$UPDATES con novedades. Para actualizar: dotfiles update"
        if [ "$NOTIFY" -eq 1 ] && command -v notify-send &>/dev/null; then
            notify-send -a Dotfiles -i software-update-available \
                "Dotfiles: $UPDATES con novedades" \
                "$(IFS=,; echo "${NAMES[*]}" | sed 's/,/, /g')"$'\n'"Ejecuta: dotfiles update"
        fi
        exit 10        # como apt-check: 10 = hay actualizaciones
    fi
}

main "$@"
