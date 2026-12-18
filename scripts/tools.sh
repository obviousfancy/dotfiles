#!/bin/bash
# =============================================================================
# tools.sh — Registro único de herramientas (lo leen check-updates y update-tools)
#
# Para agregar una herramienta nueva:
#   1. escribe su nombre en la lista que corresponda
#   2. define check_<nombre> y/o update_<nombre> (los guiones pasan a _:
#      arm-gcc → check_arm_gcc / update_arm_gcc)
# =============================================================================

# Orden en que se revisan / actualizan
TOOLS_CHECK="dotfiles system kicad octave obs freecad candle solidcraft unityhub unity-cli diversion godot godot-templates blender krita tiled ldtk dotnet git-lfs pixelorama blockbench material-maker meshlab defold renpy steam unreal arm-gcc picotool stlink bat arduino openocd-pico esp-idf pico-sdk"
TOOLS_UPDATE="system node platformio latex octave obs arm-gcc picotool stlink bat arduino freecad candle solidcraft openocd-pico unityhub unity-cli diversion godot godot-templates blender krita tiled ldtk dotnet git-lfs pixelorama blockbench material-maker meshlab defold renpy steam esp-idf pico-sdk vscode arduino-boards"

# Binarios en /opt que solo se gestionan en PC de 64 bits con apt
TOOLS_UPSTREAM=" arm-gcc picotool stlink bat arduino freecad candle openocd-pico diversion godot godot-templates blender krita tiled ldtk dotnet git-lfs pixelorama blockbench material-maker meshlab defold renpy "

# ¿El nombre $2 está en la lista $1? (alias: self = dotfiles, kicad se actualiza con system)
tool_in() { [[ " $1 " == *" $2 "* ]]; }
tool_fn() { echo "$1_${2//-/_}"; }      # tool_fn check arm-gcc → check_arm_gcc
