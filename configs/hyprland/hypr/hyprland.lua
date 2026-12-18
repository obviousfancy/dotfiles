-- Hyprland (0.55+, configuración en Lua) — cristal oscuro en blanco y negro
-- Lo propio de cada PC va en ~/.config/hypr/local.lua (fuera del repo)

local home = os.getenv("HOME")
local scripts = home .. "/.config/hypr/scripts/"
local terminal = "kitty"
local menu = "fuzzel"
local mod = "SUPER"

-- Monitores: resolución preferida, colocados automáticamente
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

hl.config({
    general = {
        gaps_in = 5,
        gaps_out = 14,
        border_size = 1,
        col = {
            active_border = "rgba(ffffffaa)",
            inactive_border = "rgba(ffffff22)",
        },
        resize_on_border = true,
        layout = "dwindle",
    },
    decoration = {
        rounding = 14,
        active_opacity = 0.92,
        inactive_opacity = 0.84,
        shadow = { enabled = true, range = 18, render_power = 3, color = 0x99000000 },
        blur = { enabled = true, size = 8, passes = 3, vibrancy = 0.1, noise = 0.02 },
    },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    input = { kb_layout = "us", follow_mouse = 1 },
    misc = { disable_hyprland_logo = true, disable_splash_rendering = true, force_default_wallpaper = 0 },
    ecosystem = { no_update_news = true, no_donation_nag = true },
})

hl.curve("suave", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 4, bezier = "suave", style = "popin 85%" })
hl.animation({ leaf = "fade", enabled = true, speed = 3, bezier = "suave" })
hl.animation({ leaf = "layers", enabled = true, speed = 3, bezier = "suave", style = "fade" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 4, bezier = "suave", style = "slide" })

-- Arranque. Se lanza desde aquí (no con systemd) para que nada de esto corra en GNOME
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE")
    hl.exec_cmd(scripts .. "wallpaper.sh")
    hl.exec_cmd("waybar")
    hl.exec_cmd("mako")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
    hl.exec_cmd("nm-applet --indicator")
end)

-- Programas
hl.bind(mod .. " + Return", hl.dsp.exec_cmd(terminal))
hl.bind(mod .. " + D", hl.dsp.exec_cmd(menu))
hl.bind(mod .. " + E", hl.dsp.exec_cmd("nautilus"))
hl.bind(mod .. " + L", hl.dsp.exec_cmd("loginctl lock-session"))
hl.bind(mod .. " + Escape", hl.dsp.exec_cmd(scripts .. "powermenu.sh"))
hl.bind("Print", hl.dsp.exec_cmd('grim -g "$(slurp)" - | wl-copy'))

-- Ventanas
hl.bind("ALT + Tab", hl.dsp.exec_cmd(scripts .. "windows.sh"))
hl.bind(mod .. " + Q", hl.dsp.window.close())
hl.bind(mod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + F", hl.dsp.window.fullscreen({ action = "toggle" }))
hl.bind(mod .. " + J", hl.dsp.layout("togglesplit"))
for _, dir in ipairs({ "left", "right", "up", "down" }) do
    hl.bind(mod .. " + " .. dir, hl.dsp.focus({ direction = dir }))
    hl.bind(mod .. " + SHIFT + " .. dir, hl.dsp.window.move({ direction = dir }))
end
for i = 1, 10 do
    local key = i % 10
    hl.bind(mod .. " + " .. key, hl.dsp.focus({ workspace = i }))
    hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end
hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Multimedia
local held = { locked = true, repeating = true }
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), held)
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), held)
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })

-- Cristal: desenfoque detrás de la barra, el lanzador, los avisos y el menú de apagado
for _, ns in ipairs({ "waybar", "launcher", "notifications", "logout_dialog" }) do
    hl.layer_rule({ match = { namespace = ns }, blur = true, ignore_alpha = 0.2 })
end

-- Opacas: donde importa el color (vídeo, navegador, juegos, diseño). kitty trae la suya
hl.window_rule({
    match = { class = "(?i).*(firefox|chrom|mpv|vlc|steam_app|unity|godot|blender|krita|gimp|inkscape|obs|freecad|kicad).*" },
    opacity = "1.0 override 1.0 override",
})
hl.window_rule({ match = { class = "kitty" }, opacity = "1.0 override 1.0 override" })
hl.window_rule({ match = { class = ".*(pavucontrol|nm-connection-editor).*" }, float = true })

local extra = io.open(home .. "/.config/hypr/local.lua")
if extra then
    extra:close()
    dofile(home .. "/.config/hypr/local.lua")
end
