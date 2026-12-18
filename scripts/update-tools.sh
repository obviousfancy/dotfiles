#!/bin/bash
# =============================================================================
# update-tools.sh — Actualiza SOLO lo que ya está instalado
# =============================================================================

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SELF_DIR/preflight.sh"
source "$SELF_DIR/versions.sh"
source "$SELF_DIR/tools.sh"

export DOTFILES_CACHE_TTL=0     # actualizar nunca usa la caché
LOG_DIR="$(cd "$SELF_DIR/.." && pwd)/logs"
mkdir -p "$LOG_DIR"
exec > >(tee -a "$LOG_DIR/update-tools.log")

FAILED=()     # lo que no se pudo actualizar, para el resumen final

# Ejecuta una función de instalación de otro script
run_installer() { bash "$SELF_DIR/$1" --run "$2"; }

# -----------------------------------------------------------------------------
# Repositorios: VS Code, Docker, KiCad (PPA/backports) y paquetes de la distro
update_system() {
    section "Paquetes del sistema"
    case $PKG_MANAGER in
        apt)    sudo apt update && sudo apt upgrade ;;
        dnf)    sudo dnf upgrade ;;
        pacman) sudo pacman -Syu ;;
    esac || FAILED+=("paquetes del sistema")

    if command -v flatpak &>/dev/null; then
        section "Flatpak"
        # El log pasa la salida por tee: sin terminal en stdout, flatpak contesta "n" solo.
        # Por eso la pregunta la hacemos aquí y flatpak va con -y
        local PEND CONFIRM
        PEND=$(LC_ALL=C flatpak remote-ls --system --updates --columns=application,download-size 2>/dev/null)
        if [ -z "$PEND" ]; then
            success "Flatpak al día"
        else
            echo "$PEND" | sed 's/?MB/ MB/; s/^/    /'
            read -rp "  ¿Actualizar Flatpak ahora? [S/n]: " CONFIRM
            case "$CONFIRM" in
                [nN]*) log "Flatpak omitido" ;;
                *)     sudo flatpak update -y || FAILED+=("Flatpak") ;;
            esac
        fi
    fi
}

# -----------------------------------------------------------------------------
update_node() {
    export NVM_DIR="$HOME/.nvm"
    [ -s "$NVM_DIR/nvm.sh" ] || return 0
    section "nvm y Node.js"
    \. "$NVM_DIR/nvm.sh"

    local LATEST CURRENT LTS
    LATEST=$(latest_github_release nvm-sh/nvm)
    if [ -z "$LATEST" ]; then
        FAILED+=("nvm")
    elif [ "v$(nvm --version)" != "$LATEST" ]; then
        curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/$LATEST/install.sh" | bash &&
        \. "$NVM_DIR/nvm.sh" || FAILED+=("nvm")
    fi

    CURRENT=$(nvm current)
    LTS=$(nvm version-remote --lts)
    if [ "$CURRENT" != "$LTS" ]; then
        if [[ "$CURRENT" == v* ]]; then
            nvm install --lts --reinstall-packages-from="$CURRENT"   # conserva paquetes globales
        else
            nvm install --lts
        fi && nvm alias default 'lts/*' || FAILED+=("Node.js")
    fi

    if npm ls -g vite &>/dev/null; then
        npm install -g vite@latest || FAILED+=("Vite")
    fi
    success "Node $(node -v)"
}

# -----------------------------------------------------------------------------
update_platformio() {
    local PIO="$HOME/.platformio/penv/bin/pio"
    [ -x "$PIO" ] || return 0
    section "PlatformIO"
    "$PIO" upgrade || FAILED+=("PlatformIO")
}

# -----------------------------------------------------------------------------
# tlmgr actualiza dentro del mismo año; un año nuevo requiere reinstalar
update_latex() {
    local TLMGR
    TLMGR=$(ls /usr/local/texlive/20*/bin/*/tlmgr 2>/dev/null | sort | tail -1)
    [ -n "$TLMGR" ] || return 0
    section "TeX Live"
    sudo "$TLMGR" update --self --all || {
        FAILED+=("TeX Live")
        warn "Si dice que tu versión es anterior a la del servidor, hay un año nuevo:"
        warn "instálalo desde Hardware Tools → LaTeX"
    }
}

# -----------------------------------------------------------------------------
# Binarios en /opt/dotfiles: install_tarball no repite una versión ya extraída,
# pero la descarga sí ocurre; por eso se compara antes
update_tarball() {
    local LINK="$1" REPO="$2" REGEX="$3" SCRIPT="$4" FUNC="$5" NAME
    [[ "$(readlink "$LINK")" == "$OPT_DIR"/* ]] || return 0
    section "$(basename "$LINK")"

    NAME=$(curl -fsSL -m 20 "https://api.github.com/repos/$REPO/releases/latest" \
        | grep '"browser_download_url"' | cut -d '"' -f4 | grep -E "$REGEX" | head -1)
    if [ -z "$NAME" ]; then
        FAILED+=("$(basename "$LINK")")
    elif [[ "$(readlink "$LINK")" == "$OPT_DIR/$(basename "$NAME" .tar.gz)/"* ]]; then
        success "Ya está en la última versión"
    else
        run_installer "$SCRIPT" "$FUNC" || FAILED+=("$(basename "$LINK")")
    fi
}

# Paquetes .deb sueltos: apt upgrade no los actualiza
update_deb() {
    local PKG="$1" REPO="$2" SCRIPT="$3" FUNC="$4" CURRENT LATEST
    CURRENT=$(dpkg-query -W -f='${Version}' "$PKG" 2>/dev/null)
    [ -n "$CURRENT" ] || return 0
    section "$PKG"

    LATEST=$(latest_github_release "$REPO")
    if [ -z "$LATEST" ]; then
        FAILED+=("$PKG")
    elif dpkg --compare-versions "$CURRENT" lt "${LATEST#v}"; then
        run_installer "$SCRIPT" "$FUNC" || FAILED+=("$PKG")
    else
        success "Ya está al día ($CURRENT)"
    fi
}

# -----------------------------------------------------------------------------
update_freecad() {
    [[ "$(readlink "$BIN_DIR/freecad")" == "$OPT_DIR"/FreeCAD_* ]] || return 0
    section "FreeCAD"

    local LATEST
    LATEST=$(latest_github_release FreeCAD/FreeCAD)
    if [ -z "$LATEST" ]; then
        FAILED+=("FreeCAD")
    elif [[ "$(readlink "$BIN_DIR/freecad")" == "$OPT_DIR/FreeCAD_$LATEST-"* ]]; then
        success "Ya está al día ($LATEST)"
    else
        run_installer hardware-tools.sh install_freecad || FAILED+=("FreeCAD")
    fi
}

# -----------------------------------------------------------------------------
update_arduino() {
    local PKG_JSON=/opt/arduino-ide/resources/app/package.json CURRENT LATEST
    [ -f "$PKG_JSON" ] || return 0
    section "Arduino IDE"

    CURRENT=$(grep -m1 '"version"' "$PKG_JSON" | cut -d '"' -f4)
    LATEST=$(latest_github_release arduino/arduino-ide)
    if [ -z "$LATEST" ]; then
        FAILED+=("Arduino IDE")
    elif [ "$CURRENT" != "${LATEST#v}" ]; then
        run_installer hardware-tools.sh install_arduino || FAILED+=("Arduino IDE")
    else
        success "Ya está al día ($CURRENT)"
    fi
}

# -----------------------------------------------------------------------------
# Una versión nueva de ESP-IDF puede romper proyectos: se pregunta antes
update_esp_idf() {
    ls -d "$HOME"/esp/esp-idf-v* &>/dev/null || return 0
    [ "$ESP_IDF_VERSION" = "latest" ] || return 0
    section "ESP-IDF"

    local LATEST confirm
    LATEST=$(latest_github_release espressif/esp-idf)
    if [ -z "$LATEST" ]; then
        FAILED+=("ESP-IDF")
    elif [ -d "$HOME/esp/esp-idf-$LATEST" ]; then
        success "Ya tienes $LATEST"
    else
        read -rp "  Instalar ESP-IDF $LATEST (la anterior se conserva) [s/N]: " confirm
        if [[ "$confirm" =~ ^[sS]$ ]]; then
            run_installer sdk-tools.sh install_espidf || FAILED+=("ESP-IDF")
        fi
    fi
}

# -----------------------------------------------------------------------------
update_pico_sdk() {
    ls -d "$HOME"/pico/pico-sdk-* &>/dev/null || return 0
    [ "$PICO_SDK_VERSION" = "latest" ] || return 0
    section "Pico SDK"

    local LATEST confirm
    LATEST=$(latest_github_release raspberrypi/pico-sdk)
    if [ -z "$LATEST" ]; then
        FAILED+=("Pico SDK")
    elif [ -d "$HOME/pico/pico-sdk-$LATEST" ]; then
        success "Ya tienes $LATEST"
    else
        read -rp "  Instalar Pico SDK $LATEST (el anterior se conserva) [s/N]: " confirm
        if [[ "$confirm" =~ ^[sS]$ ]]; then
            run_installer sdk-tools.sh install_picosdk || FAILED+=("Pico SDK")
        fi
    fi
}

update_vscode() {
    command -v code &>/dev/null || return 0
    section "Extensiones de VS Code"
    code --update-extensions || FAILED+=("extensiones de VS Code")
}

update_openocd_pico() {
    [ -f "$BIN_DIR/openocd-pico" ] || return 0
    section "openocd-pico"

    local LATEST
    LATEST=$(latest_github_release raspberrypi/pico-sdk-tools)
    if [ -z "$LATEST" ]; then
        FAILED+=("openocd-pico")
    elif grep -qF "openocd-pico-$LATEST/" "$BIN_DIR/openocd-pico"; then
        success "Ya está al día ($LATEST)"
    else
        run_installer sdk-tools.sh install_openocd_pico || FAILED+=("openocd-pico")
    fi
}

update_arduino_boards() {
    [ -d /opt/arduino-ide ] && [ -f "$HOME/.arduinoIDE/arduino-cli.yaml" ] || return 0
    section "Placas de Arduino"
    arduino_cli core update-index && arduino_cli core upgrade || FAILED+=("placas de Arduino")
}

# Envoltorios para poder actualizar una sola herramienta por nombre
update_arm_gcc() {
    update_tarball "$BIN_DIR/arm-none-eabi-gcc" xpack-dev-tools/arm-none-eabi-gcc-xpack \
        'linux-x64\.tar\.gz$' embedded-tools.sh install_arm_gcc_upstream
}
update_picotool() {
    update_tarball "$BIN_DIR/picotool" raspberrypi/pico-sdk-tools \
        'picotool-[0-9.]+-x86_64-lin\.tar\.gz$' sdk-tools.sh install_picotool_upstream
}
update_stlink() { update_deb stlink stlink-org/stlink embedded-tools.sh install_stlink_upstream; }
update_bat()    { update_deb bat sharkdp/bat embedded-tools.sh install_bat; }

update_solidcraft() {
    dpkg-query -W solidcraft &>/dev/null || return 0
    section "SolidCraft"
    sudo apt update || { FAILED+=("SolidCraft"); return; }
    solidcraft_versions

    if version_gt "$SC_GH" "$SC_CUR" && version_gt "$SC_GH" "$SC_APT"; then
        # GitHub tiene una versión que el repositorio apt aún no publica
        log "Nueva en GitHub ($SC_GH), el repositorio apt tiene ${SC_APT:-nada}: se instala el .deb"
        run_installer hardware-tools.sh install_solidcraft_github || FAILED+=("SolidCraft")
    elif version_gt "$SC_APT" "$SC_CUR"; then
        sudo apt install --only-upgrade -y solidcraft || FAILED+=("SolidCraft")
    else
        success "Ya está al día ($SC_CUR)"
    fi
}

update_unityhub() {
    dpkg-query -W unityhub &>/dev/null || return 0
    section "Unity Hub"
    sudo apt update && sudo apt install --only-upgrade -y unityhub || FAILED+=("Unity Hub")
}

# Herramientas en /opt/dotfiles: se reinstala la versión nueva (la anterior se borra)
# Uso: update_opt <nombre> <comando> <sed de la carpeta> <función de última versión> <instalador>
update_opt() {
    local CUR LATEST
    CUR=$(opt_installed "$2" "$3")
    [ -n "$CUR" ] || return 0
    section "$1"
    LATEST=$($4)
    if [ -z "$LATEST" ]; then FAILED+=("$1")
    elif [ "$CUR" = "$LATEST" ]; then success "Ya está al día ($CUR)"
    else run_installer gamedev-tools.sh "$5" || FAILED+=("$1"); fi
}
update_godot() {
    # Instalación estándar (sin C#): se cambia a Mono aunque la versión sea la misma
    if [ -L "$BIN_DIR/godot" ] || grep -q 'Godot_v[0-9.]*-stable_linux' "$BIN_DIR/godot" 2>/dev/null; then
        section "Godot"
        log "Godot estándar detectado: cambiando a Godot Mono (GDScript y C#)"
        run_installer gamedev-tools.sh install_godot || FAILED+=("Godot")
        return
    fi
    update_opt Godot godot 's/^Godot_v([0-9.]+-stable).*/\1/' latest_godot install_godot
}
update_blender() { update_opt Blender blender 's/^blender-([0-9.]+)-.*/\1/' latest_blender install_blender; }
update_krita()   { update_opt Krita   krita   's/^krita-([0-9.]+)-.*/\1/'   latest_krita   install_krita; }
update_godot_templates() {
    [ -d "$HOME/.local/share/godot/export_templates" ] || return 0
    section "Plantillas de Godot"
    local CUR LATEST
    CUR=$(ls "$HOME/.local/share/godot/export_templates" | sort -V | tail -1)
    LATEST=$(latest_godot)
    if [ -z "$LATEST" ]; then FAILED+=("Plantillas de Godot")
    elif [ "$(sed 's/\.mono$//; s/\.stable/-stable/' <<< "$CUR")" = "$LATEST" ]; then success "Ya están al día ($LATEST)"
    else run_installer gamedev-tools.sh install_godot_templates || FAILED+=("Plantillas de Godot"); fi
}
update_dotnet()      { update_opt ".NET SDK"     dotnet         's/^dotnet-//'             latest_dotnet         install_dotnet; }
update_git_lfs()     { update_opt "Git LFS"      git-lfs        's/^git-lfs-//'            latest_gitlfs         install_gitlfs; }
update_pixelorama()  { update_opt Pixelorama     pixelorama     's/^pixelorama-//'         latest_pixelorama     install_pixelorama; }
update_blockbench()  { update_opt Blockbench     blockbench     's/^Blockbench_//'         latest_blockbench     install_blockbench; }
update_material_maker() { update_opt "Material Maker" material-maker 's/^material-maker-//' latest_material_maker install_material_maker; }
update_meshlab()     { update_opt MeshLab        meshlab        's/^MeshLab([0-9.]+)-.*/\1/' latest_meshlab     install_meshlab; }
update_defold()      { update_opt Defold         defold         's/^defold-//'             latest_defold         install_defold; }
update_renpy()       { update_opt "Ren'Py"       renpy          's/^renpy-//'              latest_renpy          install_renpy; }
update_tiled()   { update_opt Tiled   tiled   's/^Tiled-([0-9.]+)_.*/\1/'   latest_tiled   install_tiled; }
update_ldtk()    { update_opt LDtk    ldtk    's/^LDtk-//'                  latest_ldtk    install_ldtk; }

# Steam: el .deb de Valve agrega su repositorio; después apt lo mantiene
update_steam() {
    dpkg-query -W steam-launcher &>/dev/null || return 0
    section "Steam"
    sudo apt update && sudo apt install --only-upgrade -y steam-launcher || FAILED+=("Steam")
}

update_unity_cli() {
    command -v unity &>/dev/null || return 0
    section "Unity CLI"
    unity self-update --yes --no-banner || FAILED+=("Unity CLI")
}

update_diversion() {
    local CUR LATEST
    CUR=$(dpkg-query -W -f='${Version}' diversiondesktop 2>/dev/null) || return 0
    [ -n "$CUR" ] || return 0
    section "Diversion Desktop"
    LATEST=$(latest_diversion)
    if [ -z "$LATEST" ]; then FAILED+=("Diversion")
    elif [ "${CUR%%-*}" = "$LATEST" ]; then success "Ya está al día (${CUR%%-*})"
    else run_installer gamedev-tools.sh install_diversion || FAILED+=("Diversion"); fi
}

update_octave() {
    [ -n "$(flatpak_version org.octave.Octave)" ] || return 0
    section "Octave"
    sudo flatpak update -y org.octave.Octave || FAILED+=("Octave")
}

update_obs() {
    [ -n "$(flatpak_version com.obsproject.Studio)" ] || return 0
    section "OBS Studio"
    sudo flatpak update -y com.obsproject.Studio || FAILED+=("OBS Studio")
}

update_candle() {
    local CUR LATEST
    if dpkg -s candle &>/dev/null; then       # .deb de GitHub (no arranca en Debian 13): se reemplaza
        section "Candle"
        run_installer hardware-tools.sh install_candle || FAILED+=("Candle")
        return
    fi
    CUR=$(opt_installed candle 's/^candle-//')
    [ -n "$CUR" ] || return 0
    section "Candle"
    LATEST=$(latest_github_release Denvi/Candle | sed 's/^v//')
    if [ -z "$LATEST" ]; then FAILED+=("Candle")
    elif [ "$CUR" = "$LATEST" ]; then success "Ya está al día ($CUR)"
    else run_installer hardware-tools.sh install_candle || FAILED+=("Candle"); fi
}

update_kicad() { update_system; }      # KiCad se actualiza con los paquetes del sistema

# Nombres válidos para "dotfiles update <nombre>" (los de TOOLS_UPDATE, más kicad)
TARGETS="$TOOLS_UPDATE"

run_target() {
    if ! tool_in "$TOOLS_UPDATE kicad" "$1"; then
        error "Herramienta desconocida: $1"
        echo "  Disponibles: $TARGETS kicad" >&2
        return 1
    fi
    if tool_in "$TOOLS_UPSTREAM" "$1" && ! use_upstream; then
        warn "$1: solo se gestiona aquí en PC de 64 bits con apt"
        return 0
    fi
    "$(tool_fn update "$1")"
}

# Submenú: elegir una herramienta, ver su versión y decidir si se actualiza
update_menu() {
    local -a LIST=($TARGETS)
    local i choice T rc confirm
    while true; do
        clear
        echo -e "${BOLD}${BLUE}  🔄  Actualizar${NC}\n"
        echo -e "  ${GREEN} 0)${NC} Todo lo instalado"
        for i in "${!LIST[@]}"; do
            printf "  ${GREEN}%2d)${NC} %s\n" $((i + 1)) "${LIST[$i]}"
        done
        echo -e "  ${RED} q)${NC} Volver\n"
        read -rp "  Selección: " choice || return 0

        case $choice in
            q) return 0 ;;
            0) main ;;
            *)
                if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -le "${#LIST[@]}" ]; then
                    T=${LIST[$((choice - 1))]}
                    bash "$SELF_DIR/check-updates.sh" "$T"
                    rc=$?
                    # 0 = al día, 10 = hay novedades, 2 = no se puede verificar
                    if [ $rc -eq 10 ] || [ $rc -eq 2 ]; then
                        read -rp "  ¿Actualizar $T ahora? [s/N]: " confirm
                        [[ "$confirm" =~ ^[sS]$ ]] && run_target "$T"
                    fi
                else
                    error "Opción no válida"; sleep 1; continue
                fi
                ;;
        esac
        echo ""
        read -rp "  Presiona Enter para volver al menú..." _ || return 0
    done
}

# =============================================================================
main() {
    check_not_root
    check_internet
    ensure_curl

    # Con nombres: solo esas herramientas (dotfiles update freecad)
    if [ $# -gt 0 ]; then
        local T
        for T in "$@"; do run_target "$T" || FAILED+=("$T"); done
        section "Resumen"
        if [ ${#FAILED[@]} -eq 0 ]; then success "Listo"
        else error "No se pudo actualizar: $(IFS=,; echo "${FAILED[*]}") (razón arriba)"; fi
        return
    fi

    local T
    for T in $TOOLS_UPDATE; do run_target "$T"; done

    section "Resumen"
    if [ ${#FAILED[@]} -eq 0 ]; then
        success "Actualización terminada"
    else
        error "No se pudo actualizar: $(IFS=,; echo "${FAILED[*]}") (razón arriba)"
    fi
    log "A mano: STM32CubeIDE, CubeMX, MATLAB y Vivado. JetBrains se actualiza desde Toolbox."
}

case "${1:-}" in
    --menu) check_not_root; check_internet; update_menu ;;
    *)      main "$@" ;;
esac
