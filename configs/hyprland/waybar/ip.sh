#!/bin/sh
# IPv4 de la interfaz que sale a internet (el módulo network de Waybar 0.12 muestra la IPv6)
DEV=$(ip -4 route show default | awk '{print $5; exit}')
ADDR=$([ -n "$DEV" ] && ip -4 -o addr show dev "$DEV" | awk '{print $4; exit}')
if [ -z "$ADDR" ]; then
    printf '\357\204\247 sin red\n'        # icono enlace roto
elif [ -d "/sys/class/net/$DEV/wireless" ]; then
    printf '\357\207\253 %s\n' "$ADDR"     # icono wifi
else
    printf '\357\204\210 %s\n' "$ADDR"     # icono cable
fi
