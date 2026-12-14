# Hyprland (configuración en Lua, el formato de Hyprland >= 0.57)
# Atajos copiados de tu Omarchy; se generan en ~/.config/hypr/hyprland.lua
{ pkgs, lib, theme, host, ... }:

let
  c = theme;

  # SUPER + SHIFT + S / Impr Pant: captura de una zona -> portapapeles + ~/Pictures/Screenshots
  screenshot = pkgs.writeShellScriptBin "screenshot" ''
    dir="$HOME/Pictures/Screenshots"
    mkdir -p "$dir"
    file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"
    if [ "$1" = "full" ]; then
      grim "$file" || exit 1
    else
      area="$(slurp)" || exit 0
      grim -g "$area" "$file" || exit 1
    fi
    wl-copy < "$file"
    notify-send -i "$file" "Captura guardada" "$file"
  '';

  # SUPER + ESCAPE / botón de encendido: abre el menú de sistema de la barra Quickshell
  # (definido en quickshell.nix, en el monitor con foco)
  powermenu = pkgs.writeShellScriptBin "powermenu" ''
    exec ${pkgs.quickshell}/bin/qs ipc call powermenu toggle
  '';

  # SUPER + CTRL + V: historial del portapapeles
  cliphistMenu = pkgs.writeShellScriptBin "clipmenu" ''
    cliphist list | rofi -dmenu -i -p "Portapapeles" | cliphist decode | wl-copy
  '';

  # F4 (XF86AudioMicMute): mutea/desmutea el micro activo y sincroniza el LED
  # del portátil. El LED platform::micmute lo gobierna el trigger "audio-micmute"
  # del kernel a partir del switch ALSA "Capture" del codec; wpctl no toca ese
  # switch, y por eso el LED se quedaba encendido siempre. Aquí lo ponemos a
  # juego con el estado real de PipeWire. `micmute --sync` solo sincroniza.
  micmute = pkgs.writeShellScriptBin "micmute" ''
    set -u
    wpctl="${pkgs.wireplumber}/bin/wpctl"
    amixer="${pkgs.alsa-utils}/bin/amixer"

    if [ "''${1:-}" != "--sync" ]; then
      "$wpctl" set-mute @DEFAULT_AUDIO_SOURCE@ toggle
    fi

    # El switch que mueve el LED está en la tarjeta HDA del codec (la que tiene
    # "Capture Switch"), no en la del HDMI.
    card=""
    for c in 0 1 2 3; do
      if "$amixer" -c "$c" contents 2>/dev/null | grep -q "name='Capture Switch'"; then
        card="$c"; break
      fi
    done
    [ -n "$card" ] || exit 0

    numid=$("$amixer" -c "$card" contents 2>/dev/null \
      | sed -n "s/^numid=\([0-9]\+\),iface=MIXER,name='Capture Switch'$/\1/p" | head -n1)
    [ -n "$numid" ] || exit 0

    if "$wpctl" get-volume @DEFAULT_AUDIO_SOURCE@ | grep -q MUTED; then
      "$amixer" -c "$card" cset "numid=$numid" off,off >/dev/null
    else
      "$amixer" -c "$card" cset "numid=$numid" on,on >/dev/null
    fi
  '';
in
{
  home.packages = [ screenshot powermenu cliphistMenu micmute ];

  xdg.configFile."hypr/hyprland.lua".text = ''
    -- Generado por home-manager (~/nixos/home/hyprland.nix). No lo edites aquí:
    -- cambia el .nix y ejecuta `rebuild`.

    local terminal    = "foot"
    local browser     = "chromium"
    local fileManager = "nautilus --new-window"
    local launcher    = "rofi -show drun"
    local mod         = "SUPER"

    -------------------------------------------------------------- Monitores
    -- Por máquina: hosts/<nombre>/host.nix -> monitors
    hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })
${lib.concatMapStrings (m: "    " + ''
  hl.monitor({ output = "${m.output}", mode = "${m.mode}", position = "${m.position}", scale = ${toString m.scale} })
'') host.monitors}
    -- Ajustes guardados desde el menú de pantallas de la barra (quickshell.nix). Van
    -- después de los de host.nix, así que mandan. El fichero devuelve la pantalla principal.
    local displaysPrimary = nil
    do
      local path = os.getenv("HOME") .. "/.config/hypr/monitors.lua"
      local f = io.open(path, "r")
      if f then
        f:close()
        local ok, res = pcall(dofile, path)
        if ok and type(res) == "string" then displaysPrimary = res end
      end
    end
    -- Escritorios fijos por pantalla (monitors.*.workspaces; el primero es el inicial)
${lib.concatMapStrings (m: lib.concatImapStrings (i: ws: "    " + ''
  hl.workspace_rule({ workspace = "${toString ws}", monitor = "${m.output}", default = ${lib.boolToString (i == 1)} })
'') (m.workspaces or [ ])) host.monitors}

    -------------------------------------------------------------- Entorno
    hl.env("XCURSOR_SIZE", "24")
    hl.env("HYPRCURSOR_SIZE", "24")
    hl.env("XCURSOR_THEME", "Adwaita")
    hl.env("GDK_BACKEND", "wayland,x11,*")
    hl.env("QT_QPA_PLATFORM", "wayland;xcb")
    hl.env("QT_QPA_PLATFORMTHEME", "gtk3")
    hl.env("QT_STYLE_OVERRIDE", "adwaita-dark")
    hl.env("MOZ_ENABLE_WAYLAND", "1")
    hl.env("ELECTRON_OZONE_PLATFORM_HINT", "wayland")

    -------------------------------------------------------------- Autoarranque
    hl.on("hyprland.start", function()
      hl.exec_cmd("qs")                                         -- barra Quickshell
      hl.exec_cmd("swaybg -m fill -i ${host.wallpaper}")        -- fondo (hosts/<nombre>/host.nix)
      hl.exec_cmd("${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent")
      hl.exec_cmd("micmute --sync")                             -- LED del micro a juego al entrar
      if displaysPrimary then                                   -- empezar en la pantalla principal
        hl.dispatch(hl.dsp.focus({ monitor = displaysPrimary }))
      end
    end)

    -------------------------------------------------------------- Aspecto (tema Wallhaven E86y2k)
    hl.config({
      general = {
        gaps_in = 5,
        gaps_out = 10,
        border_size = 2,
        col = {
          active_border = "rgb(${c.accent})",
          inactive_border = "rgba(${c.inactive_border}aa)",
        },
        resize_on_border = true,
        layout = "dwindle",
      },
      group = {
        col = {
          border_active = "rgb(${c.accent})",
          border_inactive = "rgba(${c.inactive_border}aa)",
        },
      },
      decoration = {
        rounding = 0,
        shadow = { enabled = false },
        blur = {
          enabled = true,
          size = 2,
          passes = 2,
          special = true,
          brightness = 0.6,
          contrast = 0.75,
        },
      },
      -- Sin cambio automático a HDR en pantalla completa: Chromium/Electron
      -- anuncian gestión de color y cada SUPER+F provocaba un modeset (pantallazo negro)
      render = { cm_auto_hdr = 0 },
      animations = { enabled = true },
      dwindle = { preserve_split = true, force_split = 2 }, -- 2 = nueva ventana siempre a la derecha/abajo
      misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        key_press_enables_dpms = true,
        mouse_move_enables_dpms = true,
        -- Si una ventana pide foco (p. ej. Chrome abre/activa Nautilus en otro
        -- escritorio), saltar a su escritorio y enfocarla
        focus_on_activate = true,
      },
      cursor = { hide_on_key_press = true },
    })

    hl.curve("easeOutQuint", { type = "bezier", points = { {0.23, 1}, {0.32, 1} } })
    hl.curve("linear",       { type = "bezier", points = { {0, 0}, {1, 1} } })
    hl.curve("almostLinear", { type = "bezier", points = { {0.5, 0.5}, {0.75, 1} } })
    hl.curve("quick",        { type = "bezier", points = { {0.15, 0}, {0.1, 1} } })

    hl.animation({ leaf = "global",     enabled = true, speed = 10,   bezier = "default" })
    hl.animation({ leaf = "border",     enabled = true, speed = 5.39, bezier = "easeOutQuint" })
    hl.animation({ leaf = "windows",    enabled = true, speed = 4.79, bezier = "easeOutQuint" })
    hl.animation({ leaf = "windowsIn",  enabled = true, speed = 4.1,  bezier = "easeOutQuint", style = "popin 87%" })
    hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.49, bezier = "linear",       style = "popin 87%" })
    hl.animation({ leaf = "fade",       enabled = true, speed = 3.03, bezier = "quick" })
    hl.animation({ leaf = "layers",     enabled = true, speed = 3.81, bezier = "easeOutQuint" })
    -- Sin animación al cambiar de escritorio
    hl.animation({ leaf = "workspaces", enabled = false })

    -------------------------------------------------------------- Teclado / touchpad
    hl.config({
      input = {
        kb_layout = "${if host.xkbLayout != null then host.xkbLayout else host.keymap}",
        kb_options = "compose:caps",
        repeat_rate = 40,
        repeat_delay = 250,
        follow_mouse = 1,
        sensitivity = 0,
        touchpad = {
          natural_scroll = true,
          clickfinger_behavior = false,
          scroll_factor = 0.4,
        },
      },
    })

    hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

    -------------------------------------------------------------- Reglas de ventanas
    hl.window_rule({
      name = "suppress-maximize",
      match = { class = ".*" },
      suppress_event = "maximize",
    })
    hl.window_rule({
      name = "fix-xwayland-drags",
      match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
      no_focus = true,
    })
    hl.window_rule({
      name = "float-utilities",
      match = { class = "^(org.pulseaudio.pavucontrol|nm-connection-editor|.blueman-manager-wrapped|blueman-manager|xdg-desktop-portal-gtk|imv|org.gnome.Calculator)$" },
      float = true,
    })
    hl.window_rule({
      name = "float-godot-games",
      match = { class = "^(Dark Fantasy)$" },
      float = true,
    })

    -------------------------------------------------------------- Atajos (como en Omarchy)
    -- Apps
    hl.bind(mod .. " + RETURN",          hl.dsp.exec_cmd(terminal))
    hl.bind(mod .. " + D",               hl.dsp.exec_cmd(launcher))
    hl.bind(mod .. " + SHIFT + F",       hl.dsp.exec_cmd(fileManager))
    hl.bind(mod .. " + SHIFT + N",       hl.dsp.exec_cmd(terminal .. " n"))
    hl.bind(mod .. " + SHIFT + O",       hl.dsp.exec_cmd("obsidian"))
    hl.bind(mod .. " + SHIFT + T",       hl.dsp.exec_cmd(terminal .. " btop"))
    hl.bind(mod .. " + ESCAPE",          hl.dsp.exec_cmd("powermenu"))
    hl.bind(mod .. " + CTRL + V",        hl.dsp.exec_cmd("clipmenu"))
    hl.bind(mod .. " + CTRL + L",        hl.dsp.exec_cmd("loginctl lock-session"))

    -- Capturas y utilidades
    hl.bind(mod .. " + SHIFT + S",       hl.dsp.exec_cmd("screenshot"))
    hl.bind("PRINT",                     hl.dsp.exec_cmd("screenshot"))
    hl.bind("SHIFT + PRINT",             hl.dsp.exec_cmd("screenshot full"))
    hl.bind(mod .. " + PRINT",           hl.dsp.exec_cmd("pkill hyprpicker || hyprpicker -a"))
    hl.bind(mod .. " + comma",           hl.dsp.exec_cmd("makoctl dismiss"))
    hl.bind(mod .. " + SHIFT + comma",   hl.dsp.exec_cmd("makoctl dismiss --all"))

    -- Ventanas
    hl.bind(mod .. " + Q",               hl.dsp.window.close())
    hl.bind(mod .. " + W",               hl.dsp.window.close())
    hl.bind(mod .. " + J",               hl.dsp.layout("togglesplit"))
    hl.bind(mod .. " + P",               hl.dsp.window.pseudo())
    hl.bind(mod .. " + T",               hl.dsp.window.float({ action = "toggle" }))
    hl.bind(mod .. " + F",               hl.dsp.window.fullscreen({ mode = "fullscreen" }))
    hl.bind("ALT + TAB",                 hl.dsp.window.cycle_next())
    hl.bind("ALT + SHIFT + TAB",         hl.dsp.window.cycle_next({ next = false }))

    hl.bind(mod .. " + LEFT",            hl.dsp.focus({ direction = "l" }))
    hl.bind(mod .. " + RIGHT",           hl.dsp.focus({ direction = "r" }))
    hl.bind(mod .. " + UP",              hl.dsp.focus({ direction = "u" }))
    hl.bind(mod .. " + DOWN",            hl.dsp.focus({ direction = "d" }))
    hl.bind(mod .. " + SHIFT + LEFT",    hl.dsp.window.swap({ direction = "l" }))
    hl.bind(mod .. " + SHIFT + RIGHT",   hl.dsp.window.swap({ direction = "r" }))
    hl.bind(mod .. " + SHIFT + UP",      hl.dsp.window.swap({ direction = "u" }))
    hl.bind(mod .. " + SHIFT + DOWN",    hl.dsp.window.swap({ direction = "d" }))

    -- Redimensionar con SUPER + -/= (teclas code:20 y code:21)
    hl.bind(mod .. " + code:20",         hl.dsp.window.resize({ x = -100, y = 0, relative = true }), { repeating = true })
    hl.bind(mod .. " + code:21",         hl.dsp.window.resize({ x = 100, y = 0, relative = true }), { repeating = true })
    hl.bind(mod .. " + SHIFT + code:20", hl.dsp.window.resize({ x = 0, y = -100, relative = true }), { repeating = true })
    hl.bind(mod .. " + SHIFT + code:21", hl.dsp.window.resize({ x = 0, y = 100, relative = true }), { repeating = true })

    -- Ratón
    hl.bind(mod .. " + mouse:272",       hl.dsp.window.drag(),   { mouse = true })
    hl.bind(mod .. " + mouse:273",       hl.dsp.window.resize(), { mouse = true })
    hl.bind(mod .. " + mouse_down",      hl.dsp.focus({ workspace = "e+1" }))
    hl.bind(mod .. " + mouse_up",        hl.dsp.focus({ workspace = "e-1" }))

    -- Escritorios 1-10
    for i = 1, 10 do
      local key = i % 10
      hl.bind(mod .. " + " .. key,               hl.dsp.focus({ workspace = i }))
      hl.bind(mod .. " + SHIFT + " .. key,       hl.dsp.window.move({ workspace = i }))
      hl.bind(mod .. " + SHIFT + ALT + " .. key, hl.dsp.window.move({ workspace = i, follow = false }))
    end
    hl.bind(mod .. " + TAB",             hl.dsp.focus({ workspace = "m+1" }))
    hl.bind(mod .. " + SHIFT + TAB",     hl.dsp.focus({ workspace = "m-1" }))
    hl.bind(mod .. " + CTRL + TAB",      hl.dsp.focus({ workspace = "previous_per_monitor" }))

    -- Scratchpad
    hl.bind(mod .. " + S",               hl.dsp.workspace.toggle_special("scratchpad"))
    hl.bind(mod .. " + ALT + S",         hl.dsp.window.move({ workspace = "special:scratchpad", follow = false }))

    -- Teclas multimedia
    hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
    hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
    hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true })
    hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("micmute"),                                        { locked = true })
    hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"),                  { locked = true, repeating = true })
    hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"),                  { locked = true, repeating = true })
    hl.bind("XF86AudioNext",         hl.dsp.exec_cmd("playerctl next"),       { locked = true })
    hl.bind("XF86AudioPrev",         hl.dsp.exec_cmd("playerctl previous"),   { locked = true })
    hl.bind("XF86AudioPlay",         hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
    hl.bind("XF86AudioPause",        hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
    hl.bind("XF86PowerOff",          hl.dsp.exec_cmd("powermenu"),            { locked = true })
  '';
}
