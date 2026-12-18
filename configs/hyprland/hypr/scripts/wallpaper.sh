#!/bin/sh
# Fondo propio (dotfiles hyprland wallpaper <imagen>) o el que trae el repo
WALL="$HOME/.config/hypr/wallpaper"
[ -f "$WALL" ] || WALL="$HOME/.config/hypr/default-wallpaper.svg"
pkill -x -u "$(id -u)" swaybg
exec swaybg -m fill -i "$WALL"
