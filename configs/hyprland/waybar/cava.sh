#!/bin/sh
# Barras de audio para Waybar: cava escribe números 0-7 y sed los cambia por bloques
CFG="${XDG_RUNTIME_DIR:-/tmp}/waybar-cava.conf"
cat > "$CFG" << CAVA
[general]
bars = 10
framerate = 30
[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 7
CAVA
command -v cava > /dev/null || exit 0
exec cava -p "$CFG" | sed -u 's/;//g;y/01234567/▁▂▃▄▅▆▇█/'
