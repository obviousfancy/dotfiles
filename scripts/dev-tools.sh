#!/bin/bash
# =============================================================================
# dev-tools.sh — Herramientas de desarrollo general
# Herramientas: VS Code, Git, Docker, JetBrains Toolbox, Node.js, Vite/React, MATLAB
# =============================================================================


SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SELF_DIR/preflight.sh"


LOG_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/logs"
mkdir -p "$LOG_DIR"
chmod 755 "$LOG_DIR"
# Si el log existe y es de root, tomar ownership automáticamente
if [ -f "$LOG_DIR/dev-tools.log" ] && [ ! -w "$LOG_DIR/dev-tools.log" ]; then
    sudo chown "$USER":"$USER" "$LOG_DIR/dev-tools.log"
fi
LOG_FILE="$LOG_DIR/dev-tools.log"
touch "$LOG_FILE"
chmod 644 "$LOG_FILE"
exec > >(tee -a "$LOG_FILE")

# =============================================================================
# FUNCIONES DE INSTALACIÓN
# =============================================================================

install_vscode() {
    section "Visual Studio Code"
    log "Instalando VS Code via repositorio oficial Microsoft..."
 
    case $PKG_MANAGER in
        apt)
            sudo apt install -y wget gpg &&
            wget -qO- https://packages.microsoft.com/keys/microsoft.asc \
                | sudo gpg --yes --dearmor -o /usr/share/keyrings/microsoft.gpg &&
            sudo tee /etc/apt/sources.list.d/vscode.sources > /dev/null << EOF &&
Types: deb
URIs: https://packages.microsoft.com/repos/code
Suites: stable
Components: main
Architectures: amd64,arm64,armhf
Signed-By: /usr/share/keyrings/microsoft.gpg
EOF
            sudo apt update &&
            sudo apt install -y code
            ;;
        dnf)
            sudo rpm --import https://packages.microsoft.com/keys/microsoft.asc &&
            sudo tee /etc/yum.repos.d/vscode.repo << EOF &&
[code]
name=Visual Studio Code
baseurl=https://packages.microsoft.com/yumrepos/vscode
enabled=1
gpgcheck=1
gpgkey=https://packages.microsoft.com/keys/microsoft.asc
EOF
            sudo dnf install -y code
            ;;
        pacman)
            warn "En Arch usa: yay -S visual-studio-code-bin"
            return 1
            ;;
    esac
 
    if ! command -v code &>/dev/null; then
        error "VS Code no se instaló — revisa los errores de arriba"
        return 1
    fi
    success "VS Code instalado correctamente"
}


# -----------------------------------------------------------------------------
# La lista vive en configs/vscode-extensions.txt
install_vscode_extensions() {
    section "Extensiones de VS Code"
    if ! command -v code &>/dev/null; then
        error "VS Code no está instalado — usa primero la opción 1"
        return 1
    fi

    local LIST="$SELF_DIR/../configs/vscode-extensions.txt" ext _ FAILED=0
    while read -r ext _ <&3; do
        [[ -z "$ext" || "$ext" == \#* ]] && continue
        code --install-extension "$ext" --force || FAILED=1    # --force = última versión
    done 3< "$LIST"

    if [ "$FAILED" -ne 0 ]; then
        error "Alguna extensión no se instaló (razón arriba)"
        return 1
    fi
    success "Extensiones instaladas"
}

# -----------------------------------------------------------------------------
install_git() {
    section "Git + configuración SSH"
    log "Instalando Git..."

    case $PKG_MANAGER in
        apt)    sudo apt install -y git ;;
        dnf)    sudo dnf install -y git ;;
        pacman) sudo pacman -S --noconfirm git ;;
    esac

    # Pedir datos del usuario
    echo ""
    read -rp "  Nombre para Git (ej: Juan Pérez): " GIT_NAME
    read -rp "  Email para Git (mismo que GitHub): " GIT_EMAIL
    echo ""

    if [ -z "$GIT_NAME" ] || [ -z "$GIT_EMAIL" ]; then
        error "Nombre y email son obligatorios — no se cambió la configuración"
        return 1
    fi

    git config --global user.name "$GIT_NAME"
    git config --global user.email "$GIT_EMAIL"
    git config --global init.defaultBranch main
    git config --global pull.rebase false

    # Generar clave SSH solo si no existe
    SSH_KEY="$HOME/.ssh/id_ed25519"
    if [ ! -f "$SSH_KEY" ]; then
        log "Generando clave SSH..."
        # -N "" = sin passphrase (puedes cambiar esto)
        ssh-keygen -t ed25519 -C "$GIT_EMAIL" -f "$SSH_KEY" -N ""
        eval "$(ssh-agent -s)"
        ssh-add "$SSH_KEY"
    else
        warn "Ya existe clave SSH en $SSH_KEY — no se generó una nueva"
    fi
    echo ""
    warn "Copia esta clave pública en GitHub → Settings → SSH Keys:"
    echo "  ────────────────────────────────────────"
    cat "${SSH_KEY}.pub"
    echo "  ────────────────────────────────────────"
    echo ""
    log "Para verificar conexión con GitHub: ssh -T git@github.com"

    success "Git configurado para $GIT_NAME <$GIT_EMAIL>"
}

# -----------------------------------------------------------------------------
install_docker() {
    section "Docker"
    log "Iniciando instalación de Docker..."

    case $PKG_MANAGER in
        apt)
            if is_ubuntu; then
                install_docker_ubuntu || return 1
            else
                install_docker_debian || return 1
            fi
            ;;
        dnf)
            sudo dnf config-manager --add-repo https://download.docker.com/linux/fedora/docker-ce.repo
            sudo dnf install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
            ;;
        pacman)
            sudo pacman -S --noconfirm docker docker-compose
            ;;
    esac

    if ! command -v docker &>/dev/null; then
        error "Docker no se instaló — revisa los errores de arriba"
        return 1
    fi

    sudo systemctl enable --now docker
    sudo usermod -aG docker "$USER"

    success "Docker instalado"
}

install_docker_ubuntu() {
    local CODENAME
    CODENAME=$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
    install_docker_repo ubuntu "$CODENAME"
}

install_docker_debian() {
    local CODENAME
    CODENAME=$(. /etc/os-release && echo "$VERSION_CODENAME")
    install_docker_repo debian "$CODENAME"
}

# Uso: install_docker_repo <ubuntu|debian> <codename>
install_docker_repo() {
    local DISTRO="$1" CODENAME="$2"
    local BASE="https://download.docker.com/linux/$DISTRO"

    sudo apt install -y ca-certificates curl gpg

    # Verificar antes de agregarlo — un repo inexistente rompe 'apt update'
    if ! curl -fsIL -m 15 "$BASE/dists/$CODENAME/Release" >/dev/null; then
        error "No se pudo verificar el repositorio de Docker para $DISTRO '$CODENAME'"
        return 1
    fi

    sudo install -m 0755 -d /etc/apt/keyrings &&
    curl -fsSL "$BASE/gpg" | sudo gpg --yes --dearmor -o /etc/apt/keyrings/docker.gpg &&
    sudo chmod a+r /etc/apt/keyrings/docker.gpg &&
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] $BASE $CODENAME stable" \
        | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null &&
    sudo apt update &&
    sudo apt install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
}

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
install_jetbrains() {
    section "JetBrains Toolbox"
    log "Buscando instalador de JetBrains Toolbox..."
 
    # INSTALLER=$(find ~/Downloads -name "jetbrains-toolbox-*.tar.gz" 2>/dev/null | head -1)
 
    INSTALLER=$(wait_for_file ~/Downloads "jetbrains-toolbox-*.tar.gz" "JetBrains Toolbox")
 
    log "Instalador encontrado: $(basename "$INSTALLER")"
    EXTRACTED=$(extract "$INSTALLER" "jetbrains-toolbox")
 
    # El tar.gz contiene una carpeta jetbrains-toolbox-X.X.X/
    # la movemos a /opt/ y la renombramos
    local SRC
    SRC=$(find "$EXTRACTED" -mindepth 1 -maxdepth 1 -type d -name "jetbrains-toolbox-*" | head -1)
    if [ -z "$SRC" ]; then
        error "El archivo descargado no contiene JetBrains Toolbox"
        return 1
    fi
    sudo rm -rf /opt/jetbrains-toolbox
    sudo mv "$SRC" /opt/jetbrains-toolbox
    rm -rf "$EXTRACTED"
 
    sudo chown -R "$USER":"$USER" /opt/jetbrains-toolbox
 
    # El ejecutable vive en bin/ dentro de la carpeta
    sudo ln -sf /opt/jetbrains-toolbox/bin/jetbrains-toolbox /usr/local/bin/jetbrains-toolbox
 
    success "JetBrains Toolbox instalado"
    warn "Ejecuta 'jetbrains-toolbox' para instalar WebStorm, CLion, etc."
    nohup /opt/jetbrains-toolbox/bin/jetbrains-toolbox &>/dev/null &
}


# -----------------------------------------------------------------------------
install_nodejs() {
    section "Node.js (via nvm)"
    log "Verificando nvm..."

    # nvm no se detecta con command -v porque es una función de shell, no un binario
    # Por eso verificamos si existe el directorio de instalación
    if [ ! -s "$HOME/.nvm/nvm.sh" ]; then
        NVM_VERSION=$(latest_github_release nvm-sh/nvm)
        if [ -z "$NVM_VERSION" ]; then
            error "No se instaló nvm: no se pudo consultar la última versión (razón arriba)"
            return 1
        fi
        log "Instalando nvm $NVM_VERSION..."
        curl -o- "https://raw.githubusercontent.com/nvm-sh/nvm/$NVM_VERSION/install.sh" | bash
    else
        warn "nvm ya está instalado"
    fi

    # Cargar nvm en el proceso actual del script
    # \. es equivalente a source pero más portable
    export NVM_DIR="$HOME/.nvm"
    if [ ! -s "$NVM_DIR/nvm.sh" ]; then
        error "nvm no se instaló — revisa los errores de arriba"
        return 1
    fi
    \. "$NVM_DIR/nvm.sh"

    log "Instalando Node.js LTS..."
    nvm install --lts || { error "No se pudo instalar Node.js (razón arriba)"; return 1; }

    node -v
    npm -v

    success "Node.js instalado correctamente"
    
}

# -----------------------------------------------------------------------------
install_vite_react() {
    section "Vite + React (scaffolding)"
    log "Verificando dependencias para Vite/React..."

    if ! command -v node &>/dev/null; then
        warn "Node.js no está instalado."
        read -rp "  ¿Instalar Node.js ahora? [s/N]: " confirm
        if [[ "$confirm" =~ ^[sS]$ ]]; then
            install_nodejs || return 1
        else
            error "Instala Node.js primero. Abortando."
            return 1
        fi
    fi

    # Vite se usa via npx; la instalación global es opcional
    # Solo verificamos que npm funcione
    npm install -g vite || { error "No se pudo instalar Vite (razón arriba)"; return 1; }

    success "Vite instalado globalmente"
    log "Crear proyecto nuevo: npx create-vite@latest mi-proyecto --template react"
}

# -----------------------------------------------------------------------------
install_matlab() {
    section "MATLAB"
    log "Buscando instalador de MATLAB..."

    # MATLAB descarga un .zip o instalador directo
    # INSTALLER=$(find ~/Downloads -name "matlab_*.zip" -o -name "Matlab_*" 2>/dev/null | head -1)

    INSTALLER=$(wait_for_file ~/Downloads "matlab_*.zip" "MATLAB")

    log "Instalador encontrado: $(basename "$INSTALLER")"

    EXTRACTED=$(extract "$INSTALLER" "matlab")
    # EXTRACTED = /tmp/matlab-XXXXXX/

    # El instalador está adentro del zip
    chmod +x "$EXTRACTED/install"

    # Subshell para el cd — no afecta nada afuera
    (
        cd "$EXTRACTED"
        sudo ./install
    )

    # Detectar la release instalada más reciente (R20XXa / R20XXb)
    MATLAB_DIR=$(ls -d /usr/local/MATLAB/R20* 2>/dev/null | sort | tail -1)
    if [ -z "$MATLAB_DIR" ]; then
        error "No se encontró MATLAB en /usr/local/MATLAB"
        rm -rf "$EXTRACTED"
        return 1
    fi

    # Crear entrada en el menú de aplicaciones
    mkdir -p ~/.local/share/applications
    # Se usa cat con heredoc — todo entre EOF es texto literal que se escribe al archivo
    cat > ~/.local/share/applications/matlab.desktop << EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=MATLAB
Comment=Scientific computing environment
Exec=/usr/local/bin/matlab -desktop
Icon=$MATLAB_DIR/toolbox/shared/dastudio/resources/MatlabIcon.png
Terminal=false
Categories=Development;Science;Mathematics;
EOF

    # Limpiar archivos temporales
    rm -rf "$EXTRACTED"

    # Acceso a puertos serie (para hardware con MATLAB)
    sudo usermod -aG dialout "$USER"

    update-desktop-database ~/.local/share/applications


    success "MATLAB instalado"
   
}

# =============================================================================
# MENÚ
# =============================================================================

# GNU Octave nativo (apt, 9.x): está en el PATH del sistema, así que agentes CLI,
# scripts y cron lo ejecutan sin Flatpak. "octave --no-gui", "octave archivo.m"
install_octave() {
    section "GNU Octave (nativo)"
    $PKG_INSTALL octave || { error "Octave no se instaló (razón arriba)"; return 1; }
    success "Octave $(octave --version | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+') instalado en $(command -v octave)"
}

# Última versión (11.x) por Flatpak; comando "octave-latest". Los agentes CLI con sandbox
# pueden no poder lanzar flatpak: para ellos usa install_octave
install_octave_flatpak() {
    section "GNU Octave (última, Flatpak)"
    command -v flatpak &>/dev/null || $PKG_INSTALL flatpak || return 1
    sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo &&
    sudo flatpak install -y flathub org.octave.Octave \
        || { error "Octave no se instaló (razón arriba)"; return 1; }
    mkdir -p "$HOME/.local/bin"
    printf '#!/bin/bash\nexec flatpak run org.octave.Octave "$@"\n' > "$HOME/.local/bin/octave-latest"
    chmod 755 "$HOME/.local/bin/octave-latest"
    success "Octave $(flatpak_version org.octave.Octave) instalado (comando: octave-latest)"
}

show_menu() {
    clear
    echo -e "${BOLD}${BLUE}"
    echo "  ╔══════════════════════════════════════╗"
    echo "  ║      💻  Dev Tools                   ║"
    echo "  ╚══════════════════════════════════════╝"
    echo -e "${NC}"
    print_os_info

    echo -e "  Selecciona qué instalar:\n"
    echo -e "  ${GREEN}1)${NC} VS Code          — Editor con extensiones embedded"
    echo -e "  ${GREEN}2)${NC} Git              — Control de versiones + config SSH"
    echo -e "  ${GREEN}3)${NC} Docker           — Contenedores"
    echo -e "  ${GREEN}4)${NC} JetBrains        — Toolbox (WebStorm, CLion, etc.)"
    echo -e "  ${GREEN}5)${NC} Node.js          — Runtime JavaScript (via nvm)"
    echo -e "  ${GREEN}6)${NC} Vite + React     — Scaffolding frontend"
    echo -e "  ${GREEN}7)${NC} MATLAB           — Numerical computing (requiere descarga)"
    echo -e "  ${GREEN}8)${NC} Extensiones      — Extensiones de VS Code para embebidos"
    echo -e "  ${GREEN}9)${NC} GNU Octave       — Nativo (apt): lo ven agentes CLI y scripts"
    echo -e "  ${GREEN}10)${NC} Octave última   — Flatpak 11.x, comando octave-latest"
    echo -e "  ${GREEN}a)${NC} Todo             — Instalar todas las herramientas"
    echo -e "  ${RED}q)${NC} Volver al menú principal\n"
    read -rp "  Selección: " choice
}

main() {
    check_not_root
    check_internet

    if [[ "${1:-}" == "--all" ]]; then
        install_vscode
        install_vscode_extensions
        install_git
        install_docker
        install_jetbrains
        install_nodejs
        install_vite_react
        install_matlab
        install_octave
        return
    fi

    # Tras instalar (o fallar) se vuelve a este menú; q regresa al principal
    while true; do
        show_menu

        case $choice in
            1) install_vscode ;;
            2) install_git ;;
            3) install_docker ;;
            4) install_jetbrains ;;
            5) install_nodejs ;;
            6) install_vite_react ;;
            7) install_matlab ;;
            8) install_vscode_extensions ;;
            9) install_octave ;;
            10) install_octave_flatpak ;;
            a)
                install_vscode
                install_vscode_extensions
                install_git
                install_docker
                install_jetbrains
                install_nodejs
                install_vite_react
                install_matlab
                install_octave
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
