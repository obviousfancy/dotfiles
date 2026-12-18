#!/bin/sh
# Alt+Tab: lista todas las ventanas de todos los espacios. La primera es la anterior,
# así que Enter alterna entre las dos últimas; Tab o las flechas recorren el resto
pkill -x -u "$(id -u)" fuzzel && exit 0
exec python3 -I - << 'PY'
import json, subprocess
clients = json.loads(subprocess.check_output(["hyprctl", "-j", "clients"]))
clients = sorted((c for c in clients if c["mapped"]), key=lambda c: c["focusHistoryID"])
if not clients:
    raise SystemExit
clients = clients[1:] + clients[:1]
rows = "\n".join(f'{c["workspace"]["name"]}  {c["class"]}  —  {c["title"]}'.replace("\0", " ") for c in clients)
pick = subprocess.run(["fuzzel", "--dmenu", "--index", "--prompt", "ventana  "],
                      input=rows, text=True, capture_output=True).stdout.strip()
if pick.isdigit():
    address = clients[int(pick)]["address"]
    subprocess.run(["hyprctl", "dispatch", f'hl.dsp.focus({{ window = "address:{address}" }})'])
PY
