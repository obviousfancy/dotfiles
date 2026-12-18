#!/bin/sh
# Menú de apagado: fila de cinco botones centrada, sea cual sea la resolución
pkill -x -u "$(id -u)" wlogout && exit 0
read -r X Y << PY
$(hyprctl -j monitors | python3 -I -c '
import json, sys
m = next(m for m in json.load(sys.stdin) if m["focused"])
w, h = m["width"] / m["scale"], m["height"] / m["scale"]
print(max(int((w - 700) / 2), 0), max(int((h - 140) / 2), 0))')
PY
exec wlogout -b 5 -c 12 -r 0 -L "$X" -R "$X" -T "$Y" -B "$Y" -n
