# dotfiles — Entorno de Desarrollo Embedded Linux



<div align="center">

![Badge](https://img.shields.io/badge/Ubuntu-26.04-orange)
![Badge](https://img.shields.io/badge/Arch-compatible-blue)
![Badge](https://img.shields.io/badge/Fedora-compatible-lightblue)
![Badge](https://img.shields.io/badge/Maintainer-obviousfancy-green)

</div>

# **ES**
Configuración reproducible de entorno para desarrollo de sistemas embebidos en Linux. Automatiza la instalación y configuración de herramientas de hardware, desarrollo y debug.

# **EN**
Setting up of environment for embedded systems develops on Linux.
Automate the installation and setting up of hardware tools , develop and debug apps.
---

## 🗂️ Estructura del repositorio

```
dotfiles/
├── get.sh                      # Instalador de una línea (curl | bash)
├── install.sh                  # Orquestador principal / comando dotfiles
├── scripts/
│   ├── detect-os.sh            # Detección de distro y package manager
│   ├── hardware-tools.sh       # KiCad, FreeCAD, OpenOCD, Arduino IDE, Vivado
│   ├── dev-tools.sh            # VS Code, Docker, Git, JetBrains
│   ├── embedded-tools.sh       # ARM GCC, STM32CubeIDE, debug tools
│   ├── sdk-tools.sh            # picotool, Pico SDK, ESP-IDF, PlatformIO
│   ├── gamedev-tools.sh        # Unity Hub
│   ├── gamedev-tools.sh        # Unity Hub, Godot, Blender, Krita, Tiled, LDtk, Steam
│   ├── desktop.sh              # Escritorio GNOME: Alt+Tab, dock y apariencia
│   ├── hyprland.sh             # Sesión Hyprland junto a GNOME
│   ├── tools.sh                # Registro único de herramientas (check y update)
│   ├── update-tools.sh         # Actualiza lo instalado (dotfiles update)
│   ├── check-updates.sh        # Revisa versiones sin instalar (dotfiles check)
│   └── versions.sh             # Versión de ESP-IDF (latest o fija)
├── configs/
│   ├── hyprland/               # Hyprland, Waybar, wlogout, fuzzel, mako, kitty
│   └── vscode-extensions.txt   # Extensiones de VS Code
├── docs/
│   ├── ubuntu-setup.md         # Bitácora de instalación en Ubuntu 26.04
│   ├── kicad.md                # Notas específicas de KiCad
│   └── stm32cubeide.md         # Notas específicas de STM32CubeIDE
└── logs/                       # Generado al ejecutar los scripts
```

---

## 🚀 Instalación rápida

Una línea (clona en `~/.dotfiles` y crea el comando `dotfiles`):

```bash
curl -fsSL https://raw.githubusercontent.com/Obviousfancy/dotfiles/main/get.sh | bash
```

O a mano:

```bash
git clone https://github.com/obviousfancy/dotfiles.git
cd dotfiles
./install.sh link      # crea el comando "dotfiles" en ~/.local/bin (sin sudo)
```

### El comando `dotfiles`

```bash
dotfiles                  # Menú interactivo (u = submenú de actualizaciones)
dotfiles check            # Qué hay de nuevo, sin instalar nada
dotfiles check freecad    # Revisar una sola herramienta
dotfiles update           # Actualizar todo lo instalado
dotfiles update freecad   # Actualizar una sola herramienta
dotfiles self-update      # Actualizar los propios dotfiles (git pull)
dotfiles check --fresh    # Revisar sin usar la caché de 1 hora
dotfiles timer on         # Revisión diaria automática, con aviso solo si hay novedades
dotfiles timer off        # Desactivarla (también: timer status)
dotfiles help             # Ayuda completa con ejemplos
dotfiles list             # Nombres de herramientas válidos
dotfiles all              # Instalar todo
dotfiles hw | dev | emb | sdk | game   # Una sección
dotfiles desktop          # Escritorio GNOME (Alt+Tab, dock, apariencia)
dotfiles desktop cristal  # GNOME con estilo de cristal oscuro
dotfiles desktop reset    # Volver a los valores de fábrica de GNOME
dotfiles hyprland         # Sesión Hyprland de cristal oscuro
```

El aviso del temporizador usa `notify-send` (`sudo apt install libnotify-bin`). Las versiones se consultan sin la API de GitHub (redirección de `/releases/latest`) y se guardan 1 hora en `~/.cache/dotfiles`.

`check` termina con código 10 si hay novedades (como `apt-check`), útil en scripts.
Nombres válidos: `system node platformio latex vscode arduino-boards arm-gcc picotool stlink bat arduino freecad solidcraft unityhub diversion godot blender krita tiled ldtk steam unreal openocd-pico esp-idf pico-sdk`.

---

## 🔧 Herramientas incluidas

### Hardware (EDA & Programación)
| Herramienta | Versión | Método | Notas |
|---|---|---|---|
| **KiCad** | Según distro | PPA oficial (Ubuntu) / Flathub (Debian) | PCB y esquemáticos |
| **FreeCAD** | Última estable | AppImage oficial de GitHub (SHA256 verificado) | Modelado CAD 3D |
| **SolidCraft** | Última estable | Repositorio apt oficial | Modelado CAD 3D |
| **GNU Octave** | apt 9.x (opción 9) o Flatpak 11.x (opción 10) | La nativa está en el PATH del sistema y la ven agentes CLI; la Flatpak se llama `octave-latest` | La Flatpak se actualiza con `dotfiles update octave`; la nativa con `dotfiles update system` |
| **OpenOCD** | apt | apt | Debug JTAG/SWD |
| **Arduino IDE 2** | 2.3.x | AppImage oficial | Boards Arduino/ESP |
| **Vivado** | — | Manual (AMD) | Requiere cuenta AMD |

### Game Dev
| Herramienta | Versión | Método | Notas |
|---|---|---|---|
| **Unity Hub** | Última estable | Repositorio apt oficial de Unity | Los editores se instalan desde el Hub (cuenta Unity) |
| **Diversion Desktop** | Última estable | `.deb` oficial de dl.diversion.dev (verificado contra el ETag del servidor) | No se actualiza solo: `dotfiles update diversion`. Requiere cuenta |
| **Unity CLI** | Última estable | Script oficial `unity.com/install.sh` → `~/.local/bin/unity` | `dotfiles update unity-cli` (usa `unity self-update`). Para agentes: `unity setup all` |
| **Plantillas de Godot** | Última estable | `.tpz` oficial de GitHub, SHA256 verificado → `~/.local/share/godot/export_templates` | Versión Mono; necesarias para exportar juegos |
| **.NET SDK** | Última LTS activa | Tarball oficial de Microsoft, SHA512 verificado | `/opt/dotfiles`, comando `dotnet` |
| **Git LFS** | Última estable | Release oficial (SHA256) | Más nueva que la de apt (3.6) |
| **Pixelorama** | Última estable | Release de GitHub (SHA256) | Pixel art libre |
| **Blockbench** | Última estable | AppImage oficial (SHA256), extraído | Modelado low-poly/voxel |
| **Material Maker** | Última estable | Release de GitHub (SHA256) | Texturas procedurales |
| **MeshLab** | Última estable | AppImage oficial (SHA256), extraído | Más nueva que la de apt (2022) |
| **Defold** | Última estable | Zip oficial (SHA256), incluye su JDK | Motor 2D |
| **Ren'Py** | Última estable | SDK oficial (SHA256) | Novelas visuales |
| **LMMS y LÖVE** | apt | La versión de Debian es la última estable publicada | Se actualizan con `dotfiles update system` |
| **OBS Studio** | Última estable | Flatpak oficial de Flathub (Debian solo trae la 30.x) | Comando `obs`; `dotfiles update obs` |
| **Candle** | Última estable | Se compila el tag oficial (el `.deb` de GitHub exige glibc 2.43 y no arranca en Debian 13) con las dependencias Qt5 del CI del proyecto | `/opt/dotfiles`, comando `candle`; `dotfiles hw` → 8 |
| **Godot (Mono)** | Última estable | Zip oficial de GitHub (SHA256 verificado) | GDScript y C#; `dotfiles update godot` migra una instalación estándar a Mono |
| **Blender** | Última estable | Tarball de blender.org (SHA256 verificado) | Debian ofrece una versión mayor atrás |
| **Krita** | Última estable | AppImage de download.kde.org | KDE solo publica firma GPG, no SHA256 |
| **Tiled** | Última estable | AppImage oficial de GitHub (SHA256 verificado) | Mapas 2D |
| **LDtk** | Última estable | Zip oficial de GitHub | GitHub no publica su SHA256 |
| **Steam** | Última estable | `.deb` oficial de Valve (agrega su repo apt) | Se actualiza con `apt upgrade` y solo |
| **Inkscape, GIMP, Audacity** | Según distro | apt | Se actualizan con `dotfiles update system` |
| **Unreal Engine** (binario) | — | Zip oficial de Epic (descarga manual, cuenta de Epic) | Se extrae en `~/UnrealEngine` |
| **Unreal Engine** (fuente) | Última etiqueta `-release` | Compilado desde el repo privado de Epic (`Setup.sh` → `GenerateProjectFiles.sh` → `make`) | Requiere vincular GitHub con Epic; horas y +150 GB. `dotfiles check unreal` avisa de versiones nuevas |
| **Aseprite** | — | Guía para compilarlo a mano desde el repo oficial (EULA: solo uso personal) | O comprar el binario en aseprite.org |

### Escritorio (GNOME)
`dotfiles desktop` (opción 6 del menú). No forma parte de `dotfiles all` porque cambia preferencias personales.

| Qué | Cómo queda |
|---|---|
| **Alt+Tab** | Todas las ventanas de todos los espacios de trabajo; Super+Tab agrupa por aplicación |
| **Dock** | Dash to Dock abajo: aparece al bajar el ratón y se esconde si una ventana lo tapa |
| **Apariencia** | Tema oscuro, iconos Papirus, cursor Bibata, fuente Inter y Blur my Shell |
| **Extras** | GNOME Tweaks y Extension Manager |

Usa los paquetes de la distro (no la última versión de extensions.gnome.org) porque cada extensión va atada a la versión de GNOME; se actualizan con `dotfiles update system`. Tras la primera ejecución hay que cerrar sesión.

`dotfiles desktop cristal [imagen]` añade el estilo de cristal oscuro, para que GNOME se parezca a la sesión Hyprland: barra en bloques (Open Bar), CPU/RAM/disco (Vitals, sin consultar la IP pública), dock translúcido, desenfoque en terminal y Archivos, fondo monocromo y acento gris. Open Bar y Vitals se bajan de extensions.gnome.org porque Debian no las empaqueta.

### Hyprland (cristal oscuro)
`dotfiles hyprland` (opción 7). Se instala junto a GNOME; se elige en la pantalla de inicio de sesión. Probado para Debian 13 con `trixie-backports` (Hyprland 0.55, configuración en Lua).

Incluye Waybar, menú de apagado (wlogout), lanzador (fuzzel), avisos (mako), bloqueo (hyprlock) y kitty translúcida. Los archivos de `configs/hyprland/` se enlazan en `~/.config`; lo de cada equipo va en `~/.config/hypr/local.lua`.

| Atajo | Acción |
|---|---|
| Super+Enter | Terminal |
| Super+D | Aplicaciones |
| Super+E | Archivos |
| Alt+Tab | Lista de todas las ventanas |
| Super+Q | Cerrar ventana |
| Super+V / Super+F | Flotante / pantalla completa |
| Super+1…0 (con Shift mueve) | Espacios de trabajo |
| Super+L / Super+Esc | Bloquear / menú de apagado |
| Impr Pant | Capturar una zona al portapapeles |

Cambiar el fondo: `dotfiles hyprland wallpaper <imagen>`. Quitar la configuración: `dotfiles hyprland unlink`.

### Desarrollo
| Herramienta | Método | Notas |
|---|---|---|
| **VS Code** | Repo Microsoft | Con extensiones embedded |
| **Docker** | Repo Docker Inc. | Sin sudo configurado |
| **Git** | apt + config | SSH para GitHub incluido |
| **JetBrains Toolbox** | Oficial | Gestiona CLion, etc. |
| **Android Studio** | Via Toolbox | — |

### Embedded & Debug
| Herramienta | Método | Notas |
|---|---|---|
| **ARM GCC Toolchain** | apt | Compilación Cortex-M |
| **STM32CubeIDE** | Manual (ST) | Requiere cuenta ST |
| **MATLAB** | Manual (MathWorks) | Requiere licencia |
| **GDB Multiarch** | apt | Debug remoto |
| **stlink-tools** | apt | CLI para ST-Link |
| **sigrok / PulseView** | apt | Analizador lógico |
| **minicom / picocom** | apt | Monitor serie (opción 9) |
| **esptool, mpremote, west** | apt / pipx | Opción 9: ESP32, MicroPython, Zephyr |
| **cppcheck, clang-tidy/format, doxygen, QEMU ARM** | apt | Opción 7: análisis y simulación |
| **yosys, nextpnr, openFPGALoader, Verilator, GHDL, GTKWave** | apt | Opción 8: FPGA libre (alternativa a Vivado) |
| **Rust + targets Cortex-M** | apt (rustup) | Opción 10: toolchain estable de rust-lang.org |

---

## 🐧 Compatibilidad

| Distro | Estado | Package Manager |
|---|---|---|
| Ubuntu 24.04 / 26.04 | ✅ Probado | apt |
| Debian 12+ | ✅ Compatible | apt |
| Fedora 40+ | 🟡 Scripts incluidos, no probado | dnf |
| Arch Linux | 🟡 Scripts incluidos, no probado | pacman |

---

## 📋 Bitácora de instalación

Ver [`docs/ubuntu-setup.md`](./docs/ubuntu-setup.md) para el registro completo de decisiones tomadas durante la configuración inicial.

---

## 📝 Convención de commits

| Prefijo | Uso |
|---|---|
| `feat` | Nuevo script o herramienta |
| `fix` | Corrección de bug en script |
| `docs` | Actualización de documentación |
| `refactor` | Mejora de estructura sin cambio funcional |
| `chore` | Mantenimiento general |

---

Desarrollado como parte de la formación en UNIT Electronics — I+D.
