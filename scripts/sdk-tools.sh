#!/bin/bash
# =============================================================================
# sdk-tools.sh — SDKs de microcontroladores
# Herramientas: picotool (RP2040/RP2350), Pico SDK, ESP-IDF, PlatformIO
#
# Dónde queda cada cosa:
#   picotool     → /opt/dotfiles  (binario oficial)
#   openocd-pico → /opt/dotfiles
#   Pico SDK     → ~/pico/pico-sdk-<versión>
#   ESP-IDF      → ~/esp/esp-idf-<versión>  +  ~/.espressif
#   PlatformIO   → ~/.platformio  (la misma carpeta que usa la extensión de VS Code)
# =============================================================================

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SELF_DIR/preflight.sh"
source "$SELF_DIR/versions.sh"

LOG_DIR="$(cd "$SELF_DIR/.." && pwd)/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/sdk-tools.log"
exec > >(tee -a "$LOG_FILE")

# =============================================================================
# FUNCIONES DE INSTALACIÓN
# =============================================================================

require_apt() {
    [ "$PKG_MANAGER" = "apt" ] && return 0
    warn "$1: instalación automática solo con apt"
    return 1
}

install_picotool() {
    section "picotool (Raspberry Pi Pico)"
    require_apt "picotool" || return 1

    if use_upstream; then
        install_picotool_upstream || { error "picotool no se instaló (razón arriba)"; return 1; }
    else
        sudo apt install -y picotool || { error "picotool no se instaló (razón arriba)"; return 1; }
    fi
    add_hardware_groups

    success "picotool instalado: $(picotool version 2>/dev/null | head -1)"
}

# Binario oficial de Raspberry Pi + reglas udev para usarlo sin sudo
install_picotool_upstream() {
    local FILE DIR
    sudo apt install -y libusb-1.0-0 || return 1
    FILE=$(download_github_asset raspberrypi/pico-sdk-tools 'picotool-[0-9.]+-x86_64-lin\.tar\.gz$') || return 1
    DIR=$(install_tarball "$FILE") || return 1
    sudo ln -sf "$DIR/picotool/picotool" "$BIN_DIR/picotool" &&
    curl -fsSL https://raw.githubusercontent.com/raspberrypi/picotool/master/udev/60-picotool.rules \
        | sudo tee /etc/udev/rules.d/60-picotool.rules > /dev/null &&
    sudo udevadm control --reload-rules
}

# -----------------------------------------------------------------------------
install_picosdk() {
    section "Raspberry Pi Pico SDK"
    require_apt "Pico SDK" || return 1

    local VERSION="$PICO_SDK_VERSION"
    if [ "$VERSION" = "latest" ]; then
        VERSION=$(latest_github_release raspberrypi/pico-sdk)
        if [ -z "$VERSION" ]; then
            error "No se instaló el Pico SDK: no se pudo consultar la última versión (razón arriba)"
            return 1
        fi
    fi
    success "Se instalará Pico SDK $VERSION"

    sudo apt install -y git cmake ninja-build build-essential python3 \
        || { error "No se instalaron las dependencias (razón arriba)"; return 1; }

    local SDK_DIR="$HOME/pico/pico-sdk-$VERSION"
    if [ ! -d "$SDK_DIR" ]; then
        mkdir -p "$HOME/pico"
        git clone -b "$VERSION" --depth 1 --recursive --shallow-submodules \
            https://github.com/raspberrypi/pico-sdk.git "$SDK_DIR" \
            || { error "No se pudo clonar el Pico SDK (razón arriba)"; return 1; }
    else
        warn "Ya existe $SDK_DIR — no se vuelve a clonar"
    fi

    sed -i '/^export PICO_SDK_PATH=/d' "$HOME/.bashrc"
    echo "export PICO_SDK_PATH=$SDK_DIR" >> "$HOME/.bashrc"

    success "Pico SDK instalado"
    command -v arm-none-eabi-gcc &>/dev/null \
        || warn "Falta el compilador: Embedded Tools → ARM GCC"
    warn "Abre una terminal nueva para que se cargue PICO_SDK_PATH"
}

# -----------------------------------------------------------------------------
# OpenOCD de Raspberry Pi: el de la distro no soporta RP2350.
# Se instala como 'openocd-pico' para no chocar con 'openocd'
install_openocd_pico() {
    section "OpenOCD para Pico (RP2040/RP2350)"
    if ! use_upstream; then
        warn "Solo disponible en PC de 64 bits con apt"
        return 1
    fi

    sudo apt install -y libftdi1-2 libusb-1.0-0 libhidapi-hidraw0 \
        || { error "No se instalaron las dependencias (razón arriba)"; return 1; }

    # El archivo se llama igual en todas las releases: la carpeta usa el tag
    local TAG DEST FILE
    TAG=$(latest_github_release raspberrypi/pico-sdk-tools)
    if [ -z "$TAG" ]; then
        error "No se instaló: no se pudo consultar la última versión (razón arriba)"
        return 1
    fi
    DEST="$OPT_DIR/openocd-pico-$TAG"

    if [ ! -d "$DEST" ]; then
        FILE=$(download_github_asset raspberrypi/pico-sdk-tools 'openocd-.*x86_64-lin\.tar\.gz$') || return 1
        local TMP
        TMP=$(mktemp -d -t dotfiles-XXXXXX)
        tar -xzf "$FILE" -C "$TMP" &&
        chmod 755 "$TMP" &&
        sudo mkdir -p "$OPT_DIR" &&
        sudo mv "$TMP" "$DEST" &&
        sudo chown -R root:root "$DEST" || return 1
    fi

    printf '#!/bin/sh\nexec "%s/openocd" -s "%s/scripts" "$@"\n' "$DEST" "$DEST" \
        | sudo tee "$BIN_DIR/openocd-pico" > /dev/null &&
    sudo chmod 755 "$BIN_DIR/openocd-pico" || return 1

    # Permiso para la Raspberry Pi Debug Probe sin sudo
    echo 'SUBSYSTEM=="usb", ATTR{idVendor}=="2e8a", ATTR{idProduct}=="000c", MODE="0660", GROUP="plugdev", TAG+="uaccess"' \
        | sudo tee /etc/udev/rules.d/60-pico-debugprobe.rules > /dev/null
    sudo udevadm control --reload-rules
    add_hardware_groups

    success "Instalado como 'openocd-pico' ($TAG)"
}

# -----------------------------------------------------------------------------
install_espidf() {
    section "ESP-IDF"
    require_apt "ESP-IDF" || return 1

    local VERSION="$ESP_IDF_VERSION"
    if [ "$VERSION" = "latest" ]; then
        log "Consultando la última versión estable..."
        VERSION=$(latest_github_release espressif/esp-idf)
        if [ -z "$VERSION" ]; then
            error "No se instaló ESP-IDF: no se pudo consultar la última versión (razón arriba)"
            return 1
        fi
    fi
    success "Se instalará ESP-IDF $VERSION"

    local IDF_DIR="$HOME/esp/esp-idf-$VERSION"

    sudo apt install -y git wget flex bison gperf python3 python3-pip python3-venv \
        cmake ninja-build ccache libffi-dev libssl-dev dfu-util libusb-1.0-0 \
        || { error "No se instalaron las dependencias (razón arriba)"; return 1; }

    if [ ! -d "$IDF_DIR" ]; then
        log "Clonando en $IDF_DIR..."
        mkdir -p "$HOME/esp"
        git clone -b "$VERSION" --recursive --depth 1 --shallow-submodules \
            https://github.com/espressif/esp-idf.git "$IDF_DIR" \
            || { error "No se pudo clonar ESP-IDF (razón arriba)"; return 1; }
    else
        warn "Ya existe $IDF_DIR — no se vuelve a clonar"
    fi

    "$IDF_DIR/install.sh" "$ESP_IDF_TARGETS" || {
        error "Falló el instalador de ESP-IDF (razón arriba)"
        warn "Si el clon quedó incompleto, borra $IDF_DIR y vuelve a intentar"
        return 1
    }

    # Alias en vez de cargarlo siempre: ESP-IDF solo entra al PATH cuando lo pides
    sed -i '/^alias get_idf=/d' "$HOME/.bashrc"
    echo "alias get_idf='. $IDF_DIR/export.sh'" >> "$HOME/.bashrc"
    add_hardware_groups

    success "ESP-IDF instalado"
    warn "En una terminal nueva ejecuta 'get_idf' antes de usar idf.py"
}

# -----------------------------------------------------------------------------
install_platformio() {
    section "PlatformIO Core"
    require_apt "PlatformIO" || return 1

    sudo apt install -y python3 python3-venv curl \
        || { error "No se instalaron las dependencias (razón arriba)"; return 1; }

    # Instalador oficial: crea un entorno aislado en ~/.platformio/penv
    local TMP
    TMP=$(mktemp -d -t platformio-XXXXXX)
    curl -fsSL -o "$TMP/get-platformio.py" \
        https://raw.githubusercontent.com/platformio/platformio-core-installer/master/get-platformio.py &&
    python3 "$TMP/get-platformio.py" || { error "PlatformIO no se instaló (razón arriba)"; return 1; }
    rm -rf "$TMP"

    mkdir -p "$HOME/.local/bin"
    ln -sf "$HOME/.platformio/penv/bin/pio" "$HOME/.local/bin/pio"
    if ! grep -q 'export PATH="$HOME/.local/bin:$PATH"' "$HOME/.bashrc"; then
        echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
    fi

    # Reglas udev para grabar placas sin sudo
    curl -fsSL https://raw.githubusercontent.com/platformio/platformio-core/develop/platformio/assets/system/99-platformio-udev.rules \
        | sudo tee /etc/udev/rules.d/99-platformio-udev.rules > /dev/null
    sudo udevadm control --reload-rules
    add_hardware_groups

    success "PlatformIO instalado"
    warn "Abre una terminal nueva y verifica con 'pio --version'"
}

# =============================================================================
# MENÚ
# =============================================================================

show_menu() {
    clear
    echo -e "${BOLD}${BLUE}"
    echo "  ╔══════════════════════════════════════╗"
    echo "  ║      📦  SDKs de microcontrolador    ║"
    echo "  ╚══════════════════════════════════════╝"
    echo -e "${NC}"
    print_os_info

    echo -e "  Selecciona qué instalar:\n"
    echo -e "  ${GREEN}1)${NC} picotool         — Raspberry Pi Pico (RP2040/RP2350)"
    echo -e "  ${GREEN}2)${NC} ESP-IDF          — SDK oficial ESP32 (versión: $ESP_IDF_VERSION)"
    echo -e "  ${GREEN}3)${NC} PlatformIO       — Multiplataforma"
    echo -e "  ${GREEN}4)${NC} Pico SDK         — SDK C/C++ de Raspberry Pi"
    echo -e "  ${GREEN}5)${NC} OpenOCD Pico     — Depurar RP2040/RP2350"
    echo -e "  ${GREEN}a)${NC} Todo             — Instalar todo"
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
        install_picotool
        install_picosdk
        install_openocd_pico
        install_espidf
        install_platformio
        return
    fi

    while true; do
        show_menu

        case $choice in
            1) install_picotool ;;
            2) install_espidf ;;
            3) install_platformio ;;
            4) install_picosdk ;;
            5) install_openocd_pico ;;
            a)
                install_picotool
                install_picosdk
                install_openocd_pico
                install_espidf
                install_platformio
                ;;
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
