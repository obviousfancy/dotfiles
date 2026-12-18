#!/bin/bash
# =============================================================================
# hardware-tools.sh — Herramientas EDA y programación de hardware
# Herramientas: KiCad, FreeCAD, SolidCraft, Arduino IDE, Vivado, LaTeX
# =============================================================================

# Importar detección de OS y funciones de log
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SELF_DIR/preflight.sh"


# Directorio de logs (se crea automáticamente)
LOG_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/logs"
mkdir -p "$LOG_DIR"
chmod 755 "$LOG_DIR"
# Si el log existe y es de root, tomar ownership automáticamente
if [ -f "$LOG_DIR/hardware-tools.log" ] && [ ! -w "$LOG_DIR/hardware-tools.log" ]; then
    sudo chown "$USER":"$USER" "$LOG_DIR/hardware-tools.log"
fi
LOG_FILE="$LOG_DIR/hardware-tools.log"
touch "$LOG_FILE"
chmod 644 "$LOG_FILE"
exec > >(tee -a "$LOG_FILE")

# =============================================================================
# FUNCIONES DE INSTALACIÓN — aquí pegas tu código
# =============================================================================

install_kicad() {
    section "KiCad"
    log "Consultando la última versión estable de KiCad..."

    local LATEST
    LATEST=$(latest_kicad_version)
    if [ -n "$LATEST" ]; then
        success "Última versión estable publicada: $LATEST"
    else
        warn "No se pudo consultar la última versión (razón arriba) — https://www.kicad.org/download/"
    fi

    case $PKG_MANAGER in
        apt)
            sudo apt update
            if is_ubuntu; then
                install_kicad_ubuntu "$LATEST" || return 1
            else
                install_kicad_debian "$LATEST" || return 1
            fi
            ;;
        dnf)    sudo dnf install -y kicad || return 1 ;;
        pacman) sudo pacman -S --noconfirm kicad || return 1 ;;
        *)
            warn "KiCad: instalación manual → https://www.kicad.org/download/"
            return 1
            ;;
    esac

    link_kicad_cli
    success "KiCad instalado correctamente"
}

# Ubuntu: PPA oficial de la serie (ej: 10.0.8 → kicad-10.0-releases)
install_kicad_ubuntu() {
    if [ -z "$1" ]; then
        error "No se agregó el PPA: sin la última versión no se sabe cuál usar"
        return 1
    fi
    local SERIES="${1%%.*}.0"

    local CODENAME
    CODENAME=$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")

    # Verificar que el PPA publique paquetes para esta versión de Ubuntu
    local URL="https://ppa.launchpadcontent.net/kicad/kicad-$SERIES-releases/ubuntu/dists/$CODENAME/Release"
    if ! curl -fsIL -m 15 "$URL" >/dev/null; then
        error "No se pudo verificar el PPA kicad-$SERIES-releases para '$CODENAME'"
        warn "Revisa https://launchpad.net/~kicad"
        return 1
    fi

    sudo apt install -y software-properties-common &&
    sudo add-apt-repository -y "ppa:kicad/kicad-$SERIES-releases" &&
    sudo apt update &&
    sudo apt install --install-recommends kicad &&
    sudo apt upgrade -y
}

# Debian: los PPA no funcionan aquí. Flathub trae la última; apt va atrasado
install_kicad_debian() {
    local CODENAME SUITE SOURCES STABLE_VER BPO_VER choice_kicad
    CODENAME=$(. /etc/os-release && echo "$VERSION_CODENAME")
    SUITE="$CODENAME-backports"
    SOURCES="/etc/apt/sources.list.d/debian-backports.sources"

    # Activar backports solo si apt todavía no lo conoce
    if ! apt-cache policy | grep -q "$SUITE"; then
        log "Activando $SUITE para ver la versión más nueva..."
        sudo tee "$SOURCES" > /dev/null << EOF &&
Types: deb
URIs: http://deb.debian.org/debian
Suites: $SUITE
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
EOF
        sudo apt update || return 1
    fi

    STABLE_VER=$(apt-cache madison kicad | awk -v s=" $CODENAME/main" 'index($0, s) {print $3; exit}')
    BPO_VER=$(apt-cache madison kicad | awk -v s=" $SUITE/main" 'index($0, s) {print $3; exit}')

    echo -e "\n  Versiones disponibles para Debian:\n"
    echo -e "  ${GREEN}1)${NC} Flathub    — última estable (${1:-no consultada})"
    echo -e "  ${GREEN}2)${NC} backports  — ${BPO_VER:-no disponible}"
    echo -e "  ${GREEN}3)${NC} estable    — ${STABLE_VER:-no disponible}"
    echo -e "  ${RED}q)${NC} Cancelar\n"
    read -rp "  Selección: " choice_kicad

    case $choice_kicad in
        1)
            sudo apt install -y flatpak &&
            sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo &&
            sudo flatpak install -y flathub org.kicad.KiCad &&
            warn "Si no aparece en el menú, cierra sesión. Terminal: flatpak run org.kicad.KiCad"
            ;;
        2)  sudo apt install --install-recommends -t "$SUITE" kicad ;;
        3)  sudo apt install --install-recommends kicad ;;
        *)
            warn "Instalación de KiCad cancelada"
            return 1
            ;;
    esac
}

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
install_arduino() {
 
 
    INSTALL_DIR="/opt/arduino-ide"
 
    section "Arduino IDE 2"
    log "Iniciando instalación de Arduino IDE..."
 
    # PC de 64 bits: se descarga sola la última versión. Otras: descarga manual
    if use_upstream; then
        INSTALLER=$(download_github_asset arduino/arduino-ide 'Linux_64bit\.zip$') || {
            error "No se pudo descargar Arduino IDE (razón arriba)"
            return 1
        }
    else
        INSTALLER=$(wait_for_file ~/Downloads "arduino-ide_*.zip" "Arduino IDE")
    fi
    
    # extract() retorna la ruta del tmpdir via echo
    EXTRACTED=$(extract "$INSTALLER" "arduino")
    # EXTRACTED = /tmp/arduino-XXXXXX/
 
    echo "🚀 Iniciando instalación de Arduino IDE..."
    
 
    # Cachear credenciales sudo para evitar interrupciones
    sudo -v
 
    # Mover contenido a /opt/
    local SRC
    SRC=$(find "$EXTRACTED" -mindepth 1 -maxdepth 1 -type d -name "arduino-ide_*" | head -1)
    if [ -z "$SRC" ]; then
        error "El archivo descargado no contiene Arduino IDE — no se cambió nada"
        return 1
    fi
    sudo rm -rf /opt/arduino-ide
    sudo mv "$SRC" /opt/arduino-ide || { error "No se pudo mover a /opt"; return 1; }
    rm -rf "$EXTRACTED"
 
    # --- 2. Asignar propiedad al usuario ---
    echo "🔑 Asignando permisos..."
    sudo chown -R "$USER":"$USER" "$INSTALL_DIR"
    
    # --- 3. Configurar chrome-sandbox ---
    echo "🔒 Configurando sandbox..."
    sudo chown root:root "$INSTALL_DIR/chrome-sandbox"
    sudo chmod 4755 "$INSTALL_DIR/chrome-sandbox"
    
    # --- 4. Grupo dialout para acceso a hardware ---
    echo "🔌 Agregando usuario al grupo dialout..."
    sudo usermod -aG dialout "$USER"
    
    # --- 5. Crear configuración del CLI para evitar error de JSON ---
    echo "⚙️  Creando configuración del CLI..."
    mkdir -p ~/.arduinoIDE
if [ ! -f ~/.arduinoIDE/arduino-cli.yaml ]; then
cat > ~/.arduinoIDE/arduino-cli.yaml << EOF
board_manager:
    additional_urls: []
directories:
    data: $HOME/.arduino15
    downloads: $HOME/.arduino15/staging
    user: $HOME/Arduino    
EOF
fi


    # --- 6. Wrapper para terminal ---
    echo "🔗 Creando comando 'arduino-ide' en terminal..."
    sudo tee /usr/local/bin/arduino-ide > /dev/null << 'WRAPPER'
#!/bin/bash
exec /opt/arduino-ide/arduino-ide --no-sandbox "$@"
WRAPPER
    sudo chmod +x /usr/local/bin/arduino-ide
 
    # --- 7. Acceso directo en el menú ---
    echo "🖥️  Creando acceso directo en el menú..."
    mkdir -p ~/.local/share/applications
    cat > ~/.local/share/applications/arduino-ide.desktop << EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Arduino IDE
Comment=Arduino IDE 2
Exec=$INSTALL_DIR/arduino-ide --no-sandbox
Icon=$INSTALL_DIR/resources/app/resources/icons/512x512.png
Terminal=false
Categories=Development;IDE;
StartupNotify=true
EOF
    chmod +x ~/.local/share/applications/arduino-ide.desktop || true
 
    # Registrar .desktop sin cerrar sesión
    update-desktop-database ~/.local/share/applications
    gtk-update-icon-cache -f -t ~/.local/share/icons 2>/dev/null || true
    if command -v gdbus &>/dev/null; then
        gdbus call --session \
            --dest org.gnome.Shell \
            --object-path /org/gnome/Shell \
            --method org.gnome.Shell.Eval \
            "Main.overview.hide();" 2>/dev/null || true
    fi
 
    echo ""
    echo "✅ Arduino IDE instalado correctamente en $INSTALL_DIR"
    echo "   Terminal: arduino-ide"
    echo ""
 
    success "Arduino IDE instalado correctamente"

    # Al actualizar no hace falta: las placas ya están y se actualizan aparte
    if [ ! -d "$HOME/.arduino15/packages/esp32" ] || [ ! -d "$HOME/.arduino15/packages/rp2040" ]; then
        install_arduino_boards
    fi
}



# -----------------------------------------------------------------------------
# Agrega los índices de placas e instala la última versión de cada núcleo
install_arduino_boards() {
    section "Placas ESP32 y Pico para Arduino IDE"
    if [ ! -d /opt/arduino-ide ]; then
        error "Arduino IDE no está instalado — usa primero la opción 2"
        return 1
    fi

    arduino_cli config add board_manager.additional_urls \
        https://espressif.github.io/arduino-esp32/package_esp32_index.json \
        https://github.com/earlephilhower/arduino-pico/releases/download/global/package_rp2040_index.json &&
    arduino_cli core update-index &&
    arduino_cli core install esp32:esp32 &&
    arduino_cli core install rp2040:rp2040 \
        || { error "No se instalaron las placas (razón arriba)"; return 1; }

    success "Placas ESP32 y Pico / Pico 2 listas"
}

# -----------------------------------------------------------------------------
# AppImage oficial de GitHub: los paquetes de la distro van muy atrasados.
# Se extrae en $OPT_DIR, así no hace falta FUSE
install_freecad() {
    section "FreeCAD"

    if ! use_upstream; then
        case $PKG_MANAGER in
            dnf)    sudo dnf install -y freecad ;;
            pacman) sudo pacman -S --noconfirm freecad ;;
            *)      warn "FreeCAD: instalación manual → https://www.freecad.org/downloads.php"
                    return 1 ;;
        esac
        return
    fi

    # /var/tmp porque /tmp suele estar en RAM y el AppImage es grande
    local FILE DEST WORK ICON OLD
    FILE=$(TMPDIR=/var/tmp download_github_asset FreeCAD/FreeCAD 'Linux-x86_64\.AppImage$') &&
    verify_github_asset FreeCAD/FreeCAD "$FILE" \
        || { error "FreeCAD no se instaló (razón arriba)"; return 1; }

    DEST="$OPT_DIR/$(basename "$FILE" .AppImage)"
    if [ ! -d "$DEST" ]; then
        log "Extrayendo $(basename "$FILE")..."
        WORK=$(mktemp -d -p /var/tmp dotfiles-XXXXXX) &&
        chmod +x "$FILE" &&
        ( cd "$WORK" && "$FILE" --appimage-extract >/dev/null ) &&
        chmod 755 "$WORK/squashfs-root" &&
        sudo mkdir -p "$OPT_DIR" &&
        sudo mv "$WORK/squashfs-root" "$DEST" &&
        sudo chown -R root:root "$DEST" \
            || { error "No se pudo extraer FreeCAD"; return 1; }
        rm -rf "$WORK"
    fi
    rm -rf "$(dirname "$FILE")"

    # El AppImage trae carpetas que solo su dueño puede leer
    sudo chmod -R a+rX "$DEST" &&
    sudo ln -sfn "$DEST/AppRun" "$BIN_DIR/freecad" || return 1

    # Cada versión ocupa varios GB: se borran las anteriores
    for OLD in "$OPT_DIR"/FreeCAD_*; do
        [ "$OLD" = "$DEST" ] || sudo rm -rf "$OLD"
    done

    # Nombre exacto: el AppImage también trae launch-error.svg (una X)
    ICON="$DEST/org.freecad.FreeCAD.svg"
    mkdir -p ~/.local/share/applications
    cat > ~/.local/share/applications/freecad.desktop << EOF
[Desktop Entry]
Type=Application
Name=FreeCAD
Comment=Modelado CAD 3D paramétrico
Exec=$BIN_DIR/freecad %F
Icon=$ICON
Terminal=false
Categories=Graphics;Engineering;
EOF
    update-desktop-database ~/.local/share/applications 2>/dev/null || true

    success "FreeCAD instalado correctamente"
}

# -----------------------------------------------------------------------------
# Repositorio apt oficial: después "apt upgrade" lo mantiene al día
# https://docs.solidcraft.io/guide/getting-started.html#linux-apt-repository
install_solidcraft() {
    section "SolidCraft"

    if [ "$PKG_MANAGER" != "apt" ]; then
        warn "SolidCraft: instalación manual → https://github.com/tangency-labs/solidcraft/releases"
        return 1
    fi

    # Huella de la llave que publica la documentación oficial
    local FINGERPRINT="351DF6E74FC0772042076E3CFD263F95FCB8C01A" KEY
    sudo apt install -y curl gpg || return 1
    KEY=$(mktemp -t solidcraft-XXXXXX) &&
    curl -fsSL https://apt.solidcraft.io/solidcraft.gpg -o "$KEY" \
        || { error "No se pudo descargar la llave de SolidCraft"; return 1; }
    if ! gpg --show-keys --with-colons "$KEY" | grep -q "^fpr:.*:$FINGERPRINT:"; then
        error "La llave no coincide con la huella oficial: no se agregó el repositorio"
        return 1
    fi

    sudo gpg --dearmor --yes -o /usr/share/keyrings/solidcraft.gpg "$KEY" &&
    echo "deb [signed-by=/usr/share/keyrings/solidcraft.gpg] https://apt.solidcraft.io stable main" \
        | sudo tee /etc/apt/sources.list.d/solidcraft.list >/dev/null &&
    sudo apt update &&
    sudo apt install -y solidcraft \
        || { error "SolidCraft no se instaló (razón arriba)"; return 1; }
    rm -f "$KEY"

    success "SolidCraft instalado correctamente"
}

# -----------------------------------------------------------------------------
# Instala el .deb de la última release de GitHub (con SHA256 verificado).
# Es el mismo paquete: apt lo sigue actualizando después. Sirve cuando el
# repositorio apt todavía no publicó la versión nueva
# Candle: controlador GRBL (CNC) con visor de G-code. El .deb oficial 11.11 está compilado con
# glibc 2.43 (Ubuntu 26.04) y no arranca en Debian 13 (glibc 2.41), así que se compila el tag
# oficial con las mismas dependencias Qt5 que usa el CI del proyecto (release-linux.yml)
install_candle() {
    section "Candle (GRBL) — compilado desde el código fuente"
    use_upstream || { warn "Candle: https://github.com/Denvi/Candle"; return 1; }
    local VER WORK DEST OLD
    VER=$(latest_github_release Denvi/Candle | sed 's/^v//')
    [ -n "$VER" ] || { error "No se pudo consultar la última versión de Candle"; return 1; }
    DEST="$OPT_DIR/candle-$VER"

    if [ ! -d "$DEST" ]; then
        # El .deb de GitHub no arranca aquí: si quedó instalado, se quita
        dpkg -s candle &>/dev/null && { sudo apt remove -y candle || return 1; }
        sudo apt install -y git cmake build-essential qtbase5-dev libqt5opengl5-dev \
            libqt5serialport5-dev qtscript5-dev qttools5-dev qttools5-dev-tools \
            libqt5websockets5-dev qtmultimedia5-dev || return 1
        WORK=$(mktemp -d -p /var/tmp dotfiles-XXXXXX) || return 1
        log "Descargando el código de Candle v$VER (HTTPS; el proyecto no publica hash del código)..."
        git clone -q --depth 1 --branch "v$VER" https://github.com/Denvi/Candle.git "$WORK/src" &&
        cmake -S "$WORK/src" -B "$WORK/build" -DCMAKE_BUILD_TYPE=Release \
            -DCMAKE_INSTALL_PREFIX="$WORK/out" >/dev/null &&
        log "Compilando (unos minutos)..." &&
        cmake --build "$WORK/build" --parallel "$(nproc)" &&
        cmake --install "$WORK/build" >/dev/null \
            || { error "Candle no compiló (razón arriba)"; rm -rf "$WORK"; return 1; }
        [ -x "$WORK/out/candle" ] || { error "La compilación no produjo el ejecutable"; rm -rf "$WORK"; return 1; }
        chmod 755 "$WORK/out" &&
        sudo mkdir -p "$OPT_DIR" && sudo mv "$WORK/out" "$DEST" &&
        sudo chown -R root:root "$DEST" && sudo chmod -R a+rX "$DEST" \
            || { error "No se pudo instalar Candle en $OPT_DIR"; return 1; }
        rm -rf "$WORK"
    fi
    sudo rm -f "$BIN_DIR/candle" &&
    printf '#!/bin/bash\nexec "%s/candle" "$@"\n' "$DEST" | sudo tee "$BIN_DIR/candle" >/dev/null &&
    sudo chmod 755 "$BIN_DIR/candle" || return 1
    for OLD in "$OPT_DIR"/candle-*; do
        if [ -e "$OLD" ] && [ "$OLD" != "$DEST" ]; then sudo rm -rf "$OLD"; fi
    done
    add_hardware_groups      # el puerto serie del Arduino/GRBL (/dev/ttyUSB*, /dev/ttyACM*) es del grupo dialout
    write_desktop candle "Candle" "Development;Engineering;" "" "candle"
    success "Candle $VER compilado e instalado (comando: candle)"
}

install_solidcraft_github() {
    section "SolidCraft (desde GitHub)"
    local ARCH FILE
    case "$(uname -m)" in
        x86_64)  ARCH=x86_64 ;;
        aarch64) ARCH=aarch64 ;;
        *) error "Arquitectura sin paquete oficial: $(uname -m)"; return 1 ;;
    esac

    FILE=$(download_github_asset tangency-labs/solidcraft "solidcraft-[0-9.]+-linux-$ARCH\\.deb\$") &&
    verify_github_asset tangency-labs/solidcraft "$FILE" &&
    sudo apt install -y "$FILE" \
        || { error "SolidCraft no se actualizó (razón arriba)"; return 1; }
    rm -rf "$(dirname "$FILE")"

    success "SolidCraft instalado desde GitHub"
}

# -----------------------------------------------------------------------------
install_latex() {
    section "LaTeX (TeX Live)"
    log "Iniciando instalación de LaTeX..."

    # ─── PEGA TU CÓDIGO AQUÍ ────────────────────────────────────────────────
    # Nota: texlive-full pesa ~5 GB. Si quieres versión ligera usa texlive-base
    case $PKG_MANAGER in
        apt)
        
            # Verify the mirror repositories for the latest TeX Live distribution
            # https://www.tug.org/texlive/quickinstall.html
            
            # Carpeta temporal nueva: evita reutilizar un instalador viejo de /tmp
            # El subshell aísla el cd
            (
                cd "$(mktemp -d -t texlive-XXXXXX)" &&
                wget https://mirror.ctan.org/systems/texlive/tlnet/install-tl-unx.tar.gz &&
                tar -xzf install-tl-unx.tar.gz &&
                cd install-tl-2* &&
                sudo perl ./install-tl --no-interaction
            ) || { error "LaTeX no se instaló (razón arriba)"; return 1; }

            # El PATH debe apuntar al año recién instalado: se reemplaza la línea anterior
            TEXBIN=$(ls -d /usr/local/texlive/20*/bin/x86_64-linux 2>/dev/null | sort | tail -1)
            if [ -n "$TEXBIN" ]; then
                sed -i '\|^export PATH=/usr/local/texlive/|d' "$HOME/.bashrc"
                echo "export PATH=$TEXBIN:\$PATH" >> "$HOME/.bashrc"
            fi

           # En lugar de pdflatex --version, agregar esto:
            warn "Abre una terminal nueva y ejecuta 'pdflatex --version' para verificar la instalación"
            #If all works fine, you can view this output 
            #pdfTeX <your-version> (TeX Live <your current year>)
            # tu código aquí
            ;;
        *)
            warn "LaTeX: instalación automática solo con apt"
            return 1
            ;;
    esac
    # ────────────────────────────────────────────────────────────────────────

    success "LaTeX instalado correctamente"
}

# -----------------------------------------------------------------------------
install_vivado() {
    section "Vivado (AMD/Xilinx)"
    # Vivado no tiene instalación automática — requiere cuenta AMD
    # Este bloque guía al usuario y abre el navegador
    warn "Vivado requiere descarga manual desde AMD."
    echo ""
    echo -e "  ${CYAN}1.${NC} Crea cuenta en:  https://www.amd.com/en/registration"
    echo -e "  ${CYAN}2.${NC} Descarga desde:  https://www.xilinx.com/support/download.html"
    echo -e "  ${CYAN}3.${NC} Guarda el instalador en ~/Downloads"
    echo -e "  ${CYAN}4.${NC} Vuelve a ejecutar este script"
    echo ""

    # Buscar si ya existe el instalador descargado
    # INSTALLER=$(find ~/Downloads -name "Xilinx_Vivado_*.tar.gz" 2>/dev/null | head -1)

    INSTALLER=$(wait_for_file ~/Downloads "Xilinx_Vivado_*.sh" "Vivado")

    log "Instalador encontrado: $INSTALLER"

    # ─── PEGA TU CÓDIGO DE INSTALACIÓN AQUÍ ─────────────────────────────────

    # ────────────────────────────────────────────────────────────────────────
}

# =============================================================================
# MENÚ — no modificar esta sección
# =============================================================================

show_menu() {
    clear
    echo -e "${BOLD}${BLUE}"
    echo "  ╔══════════════════════════════════════╗"
    echo "  ║      🔧  Hardware Tools              ║"
    echo "  ╚══════════════════════════════════════╝"
    echo -e "${NC}"
    print_os_info

    echo -e "  Selecciona qué instalar:\n"
    echo -e "  ${GREEN}1)${NC} KiCad             — EDA para PCB y esquemáticos"
    echo -e "  ${GREEN}2)${NC} Arduino IDE 2     — Placas Arduino / ESP32"
    echo -e "  ${GREEN}3)${NC} LaTeX             — Redacción técnica y reportes"
    echo -e "  ${GREEN}4)${NC} Vivado            — FPGA (AMD/Xilinx)"
    echo -e "  ${GREEN}5)${NC} Placas Arduino    — Núcleos ESP32 y Pico"
    echo -e "  ${GREEN}6)${NC} FreeCAD           — Modelado CAD 3D"
    echo -e "  ${GREEN}7)${NC} SolidCraft        — Modelado CAD 3D (repositorio apt)"
    echo -e "  ${GREEN}8)${NC} Candle            — Controlador GRBL / CNC con visor de G-code"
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

    # Si se llama con --all desde install.sh, instala todo sin menú
    if [[ "${1:-}" == "--all" ]]; then
        install_kicad
        install_freecad
        install_solidcraft
        install_candle
        install_arduino
        install_latex
        install_vivado
        return
    fi

    # Tras instalar (o fallar) se vuelve a este menú; q regresa al principal
    while true; do
        show_menu

        case $choice in
            1) install_kicad ;;
            2) install_arduino ;;
            3) install_latex ;;
            4) install_vivado ;;
            5) install_arduino_boards ;;
            6) install_freecad ;;
            7) install_solidcraft ;;
            8) install_candle ;;
            a)
                install_kicad
                install_freecad
                install_solidcraft
                install_candle
                install_arduino
                install_latex
                install_vivado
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
