#!/bin/bash
# =============================================================================
# install.sh — Orquestador principal del entorno de desarrollo
# Autor: Obviousfancy
# Repo:  https://github.com/Obviousfancy/dotfiles
# =============================================================================

#set -e

# readlink -f: funciona también cuando se ejecuta como el comando "dotfiles" (enlace)
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
mkdir -p "$SCRIPT_DIR/logs"

chmod +x "$SCRIPT_DIR/scripts/"*.sh

# Cargar preflight (que a su vez carga detect-os)
source "$SCRIPT_DIR/scripts/preflight.sh"
source "$SCRIPT_DIR/scripts/tools.sh"

# Colores ya disponibles via detect-os
menu() {
  while true; do
    clear
    echo -e "${BOLD}${BLUE}"
    echo "  ╔══════════════════════════════════════════════════╗"
    echo "  ║         Dotfiles — Entorno Embedded Linux        ║"
    echo "  ║                 by Obviousfancy                  ║"
    echo "  ╚══════════════════════════════════════════════════╝"
    echo -e "${NC}"
    print_os_info

    echo -e "  Selecciona qué instalar:\n"
    echo -e "  ${GREEN}1)${NC} 🔧 Hardware Tools   (KiCad, FreeCAD, SolidCraft, Arduino, LaTeX, Vivado)"
    echo -e "  ${GREEN}2)${NC} 💻 Dev Tools         (VS Code, Docker, Git, JetBrains)"
    echo -e "  ${GREEN}3)${NC} 🔬 Embedded Tools    (ARM GCC, STM32CubeIDE, OpenOCD)"
    echo -e "  ${GREEN}4)${NC} 📦 SDKs              (picotool, Pico SDK, ESP-IDF, PlatformIO)"
    echo -e "  ${GREEN}5)${NC} 🎮 Game Dev          (Unity, Godot, Blender, Krita, Steam...)"
    echo -e "  ${GREEN}6)${NC} 🎨 Escritorio GNOME  (Alt+Tab, dock, iconos, cursor, fuente)"
    echo -e "  ${GREEN}7)${NC} 🪟 Hyprland          (sesión de cristal oscuro junto a GNOME)"
    echo -e "  ${GREEN}a)${NC} 🚀 Todo              (instalación completa)"
    echo -e "  ${GREEN}u)${NC} 🔄 Actualizar        (solo lo ya instalado)"
    echo -e "  ${RED}q)${NC} Salir\n"
    read -rp "  Selección: " choice || break

    case $choice in
        1) bash "$SCRIPT_DIR/scripts/hardware-tools.sh" ;;
        2) bash "$SCRIPT_DIR/scripts/dev-tools.sh" ;;
        3) bash "$SCRIPT_DIR/scripts/embedded-tools.sh" ;;
        4) bash "$SCRIPT_DIR/scripts/sdk-tools.sh" ;;
        5) bash "$SCRIPT_DIR/scripts/gamedev-tools.sh" ;;
        6)
            bash "$SCRIPT_DIR/scripts/desktop.sh"
            read -rp "  Presiona Enter para volver al menú..." _ || break
            ;;
        7)
            bash "$SCRIPT_DIR/scripts/hyprland.sh"
            read -rp "  Presiona Enter para volver al menú..." _ || break
            ;;
        u)
            bash "$SCRIPT_DIR/scripts/update-tools.sh" --menu
            continue
            ;;
        a)
            bash "$SCRIPT_DIR/scripts/hardware-tools.sh" --all
            bash "$SCRIPT_DIR/scripts/dev-tools.sh" --all
            bash "$SCRIPT_DIR/scripts/embedded-tools.sh" --all
            bash "$SCRIPT_DIR/scripts/sdk-tools.sh" --all
            bash "$SCRIPT_DIR/scripts/gamedev-tools.sh" --all
            post_install    # solo aquí: cada sección ya añade sus propios permisos
            ;;
        q) echo "  Saliendo."; break ;;
        *) error "Opción no válida"; sleep 1; continue ;;
    esac
  done
}

# Lista los nombres de herramientas registrados (tools.sh), en columnas legibles
tools_list() {
    echo -e "${BOLD}Revisar y actualizar${NC} (dotfiles check|update <nombre>):"
    echo "$TOOLS_UPDATE kicad" | fold -s -w 66 | sed 's/^/    /'
    local ONLY="" T
    for T in $TOOLS_CHECK; do [ "$T" = dotfiles ] || tool_in "$TOOLS_UPDATE kicad" "$T" || ONLY="$ONLY $T"; done
    echo -e "${BOLD}Solo revisar${NC} (se actualizan desde su menú: dotfiles <sección>):"
    echo "$ONLY" | fold -s -w 66 | sed 's/^ */    /'
}

usage() {
    echo -e "${BOLD}${BLUE}dotfiles${NC} — entorno de desarrollo: embedded, hardware y game dev"
    cat << 'HELP'

USO
    dotfiles [comando] [opciones]

INSTALAR
    dotfiles                Menú interactivo
    dotfiles all            Instalar todo (lo manual espera la descarga en ~/Downloads)
    dotfiles hw             Hardware: KiCad, FreeCAD, SolidCraft, Arduino, LaTeX, Vivado
    dotfiles dev            Desarrollo: VS Code, Docker, Git, JetBrains, MATLAB
    dotfiles emb            Embedded: ARM GCC, STM32CubeIDE, OpenOCD, debug y serie
    dotfiles sdk            SDKs: picotool, Pico SDK, ESP-IDF, PlatformIO
    dotfiles game           Game Dev: Unity, Godot, Blender, Krita, Tiled, LDtk, Steam...
    dotfiles desktop        Escritorio GNOME: Alt+Tab, dock y apariencia (no va en "all")
    dotfiles desktop cristal [imagen]  GNOME de cristal oscuro, parecido a Hyprland
    dotfiles desktop reset  Volver el escritorio a los valores de fábrica
    dotfiles hyprland       Sesión Hyprland de cristal oscuro (no va en "all")
    dotfiles hyprland wallpaper <imagen>   Cambiar el fondo

REVISAR Y ACTUALIZAR
    dotfiles check [nombre...]     Compara lo instalado con lo último publicado.
                                   No instala nada. Termina con código 10 si hay novedades
        --fresh                    Sin la caché de 1 hora
        --notify                   Silencioso; avisa con una notificación de escritorio
    dotfiles update [nombre...]    Actualiza todo lo instalado, o solo lo que indiques
    dotfiles self-update           Actualiza los propios dotfiles (git pull)
    dotfiles timer on|off|status   Revisión diaria automática con aviso (sin sudo)

OTROS
    dotfiles list                  Nombres de herramientas válidos
    dotfiles agents                Dejar listo para agentes CLI: kicad-cli (Flatpak) y unity setup all
                                   (úsalo si instalaste KiCad o Unity CLI a mano)
    dotfiles link                  Crear el comando "dotfiles" en ~/.local/bin
    dotfiles help                  Esta ayuda

EJEMPLOS
    dotfiles check                 ¿Hay algo nuevo?
    dotfiles check freecad         Solo FreeCAD
    dotfiles update godot blender  Actualizar esas dos
    dotfiles timer on              Que avise cada día si hay novedades

HELP
    tools_list
    echo ""
    echo "Más: https://github.com/Obviousfancy/dotfiles"
}

# Descarga los commits nuevos del repo. Termina con exit: el script que se
# está ejecutando acaba de cambiar en disco y bash no debe seguir leyéndolo
self_update() {
    local N
    git -C "$SCRIPT_DIR" rev-parse --git-dir &>/dev/null \
        || { error "$SCRIPT_DIR no es un repositorio git"; exit 1; }
    log "Buscando cambios en el repo..."
    git -C "$SCRIPT_DIR" fetch --quiet || { error "No se pudo consultar el remoto"; exit 1; }
    N=$(git -C "$SCRIPT_DIR" rev-list --count 'HEAD..@{u}')
    if [ "$N" -eq 0 ]; then
        success "Ya tienes la última versión ($(git -C "$SCRIPT_DIR" rev-parse --short HEAD))"
        exit 0
    fi
    echo ""
    git -C "$SCRIPT_DIR" log --oneline 'HEAD..@{u}'
    echo ""
    if git -C "$SCRIPT_DIR" pull --ff-only --quiet; then
        success "Dotfiles actualizado ($N commits)"
        exit 0
    fi
    error "No se pudo actualizar: tienes cambios locales o el historial divergió"
    warn "Revisa: git -C $SCRIPT_DIR status"
    exit 1
}

# Temporizador único (systemd de usuario, sin sudo): revisa una vez al día y
# avisa con una notificación solo si hay novedades. No instala nada por su cuenta
timer_cmd() {
    local DIR="$HOME/.config/systemd/user"
    case "$1" in
        on)
            command -v systemctl &>/dev/null || { error "Requiere systemd"; return 1; }
            mkdir -p "$DIR"
            cat > "$DIR/dotfiles-check.service" << UNIT
[Unit]
Description=Dotfiles: buscar versiones nuevas

[Service]
Type=oneshot
ExecStart="$SCRIPT_DIR/install.sh" check --notify
SuccessExitStatus=10
Nice=19
IOSchedulingClass=idle
UMask=0077
TimeoutStartSec=10min
UNIT
            cat > "$DIR/dotfiles-check.timer" << UNIT
[Unit]
Description=Dotfiles: revisión diaria de versiones

[Timer]
OnCalendar=daily
RandomizedDelaySec=1h
Persistent=true

[Install]
WantedBy=timers.target
UNIT
            systemctl --user daemon-reload &&
            systemctl --user enable --now dotfiles-check.timer &&
                success "Temporizador activado: revisión diaria con aviso solo si hay novedades"
            command -v notify-send &>/dev/null \
                || warn "Para recibir el aviso instala: sudo apt install libnotify-bin"
            ;;
        off)
            systemctl --user disable --now dotfiles-check.timer 2>/dev/null
            rm -f "$DIR/dotfiles-check.timer" "$DIR/dotfiles-check.service"
            systemctl --user daemon-reload
            success "Temporizador desactivado"
            ;;
        status)
            systemctl --user list-timers dotfiles-check.timer --no-pager 2>/dev/null | grep -q dotfiles \
                || { warn "El temporizador no está activo (dotfiles timer on)"; return 0; }
            systemctl --user list-timers dotfiles-check.timer --no-pager
            ;;
        *) error "Uso: dotfiles timer on|off|status"; return 1 ;;
    esac
}

# Acepta "dotfiles update freecad" y "./install.sh --update freecad"
case "${1:-}" in
    check|update|link|agents|timer|all|hw|dev|emb|sdk|game|desktop|hyprland|help|list|self-update) set -- "--$1" "${@:2}" ;;
esac

case "${1:-}" in
    --help|-h) usage ;;
    --list) tools_list ;;
    --agents) setup_agents ;;
    --link) link_dotfiles && success "Listo: ya puedes usar 'dotfiles check' y 'dotfiles update'" ;;
    --timer) timer_cmd "${2:-status}" ;;
    --check) bash "$SCRIPT_DIR/scripts/check-updates.sh" "${@:2}" ;;
    --self-update) self_update ;;
    --all)
        preflight_check
        bash "$SCRIPT_DIR/scripts/hardware-tools.sh" --all
        bash "$SCRIPT_DIR/scripts/dev-tools.sh" --all
        bash "$SCRIPT_DIR/scripts/embedded-tools.sh" --all
        bash "$SCRIPT_DIR/scripts/sdk-tools.sh" --all
        bash "$SCRIPT_DIR/scripts/gamedev-tools.sh" --all

        post_install    # ← agregar aquí
        ;;
    --hw)  bash "$SCRIPT_DIR/scripts/hardware-tools.sh" ;;
    --dev) bash "$SCRIPT_DIR/scripts/dev-tools.sh" ;;
    --emb) bash "$SCRIPT_DIR/scripts/embedded-tools.sh" ;;
    --sdk) bash "$SCRIPT_DIR/scripts/sdk-tools.sh" ;;
    --game) bash "$SCRIPT_DIR/scripts/gamedev-tools.sh" ;;
    --desktop) bash "$SCRIPT_DIR/scripts/desktop.sh" "${@:2}" ;;
    --hyprland) bash "$SCRIPT_DIR/scripts/hyprland.sh" "${@:2}" ;;
    --update) bash "$SCRIPT_DIR/scripts/update-tools.sh" "${@:2}" ;;
    -*|[a-z]*)
        error "Comando desconocido: $1"
        echo "  Usa 'dotfiles help' para ver los comandos disponibles." >&2
        exit 1
        ;;
    *)
        preflight_check  # Solo aparece en el flujo interactivo normal
        menu

        ;;
esac
