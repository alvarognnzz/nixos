# Paleta sacada de tu tema actual de Omarchy: "Wallhaven E86y2k"
# (~/.config/omarchy/themes/wallhaven-e86y2k/colors.toml)
#
# Todos los programas (Hyprland, Quickshell, rofi, foot, mako, hyprlock...)
# leen los colores de aquí. Cambia un valor y haz `rebuild` para aplicarlo.
# Los valores van SIN "#"; usa theme.hex.<color> si necesitas "#rrggbb".
let
  c = {
    accent = "7d7d7d";
    selection = "1a1a1a";
    selection_foreground = "010101";
    muted = "5c5a54";

    background = "010101";
    lighter_background = "1a1a1a";

    foreground = "f6f6f6";
    dark_foreground = "b9b9b9";
    light_foreground = "f7f7f7";
    bright_foreground = "f8f8f8";

    inactive_border = "595959";

    red = "939393";
    yellow = "eeeeee";
    orange = "a3a3a3";
    green = "bfbfbf";
    cyan = "d7d7d7";
    blue = "7d7d7d";
    magenta = "a9a9a9";
    brown = "626262";

    bright_red = "a5a5a5";
    bright_yellow = "f5f5f5";
    bright_green = "d3d3d3";
    bright_cyan = "eaeaea";
    bright_blue = "8f8f8f";
    bright_magenta = "bcbcbc";
  };
in
c // {
  hex = builtins.mapAttrs (_: v: "#" + v) c;

  font = {
    mono = "JetBrainsMono Nerd Font";
    size = 9; # igual que tu foot actual
  };

  wallpaper = ../assets/wallpaper.jpg;
  iconTheme = "Yaru-red";
}
