#!/usr/bin/python3 -I
# Un círculo por espacio de trabajo. Sustituye a hyprland/workspaces de Waybar 0.12,
# cuyos clics no funcionan con la configuración Lua de Hyprland
import json, os, socket, subprocess, sys

number = int(sys.argv[1])

def show():
    def query(what):
        return json.loads(subprocess.check_output(["hyprctl", "-j", what]))
    active = query("activeworkspace")["id"] == number
    used = any(w["id"] == number and w["windows"] for w in query("workspaces"))
    print(json.dumps({"text": "\uf111" if active else "\uf10c",
                      "class": "active" if active else "used" if used else "empty"}), flush=True)

path = f'{os.environ["XDG_RUNTIME_DIR"]}/hypr/{os.environ["HYPRLAND_INSTANCE_SIGNATURE"]}/.socket2.sock'
with socket.socket(socket.AF_UNIX) as events:
    events.connect(path)
    show()
    for line in events.makefile(errors="replace"):
        if line.startswith(("workspace", "focusedmon", "openwindow", "closewindow", "movewindow")):
            show()
