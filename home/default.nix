# Escritorio y dotfiles del usuario (home-manager)
{ pkgs, vars, theme, host, ... }:

let
  c = theme;
  h = theme.hex;
in
{
  imports = [
    ./hyprland.nix
    ./quickshell.nix
    ./rofi.nix
  ];

  home.username = vars.username;
  home.homeDirectory = "/home/${vars.username}";
  home.stateVersion = host.stateVersion;

  # ------------------------------------------------------------ Aplicaciones
  home.packages = with pkgs; [
    # Estilo Qt adwaita-dark (se activa solo en Hyprland, ver bloque qt más abajo)
    adwaita-qt
    adwaita-qt6
    # Navegadores y apps
    chromium
    firefox
    nautilus
    obsidian
    vscode
    libreoffice-fresh
    papers # visor de PDF
    mpv
    imv
    qbittorrent
    audacity
    lutris
    umu-launcher # Lutris lo usa para ejecutar juegos con Proton

    # Terminal y CLI (gh se instala con programs.gh)
    eza
    bat
    fd
    ripgrep
    fzf
    zoxide
    jq
    yt-dlp
    claude-code # CLI oficial: `claude`

    # Escritorio Wayland
    wl-clipboard
    cliphist
    grim
    slurp
    swappy
    hyprpicker
    brightnessctl
    playerctl
    swaybg
    libnotify
    hyprpolkitagent
    networkmanagerapplet
    pavucontrol
  ];

  # ------------------------------------------------------------ Shell
  programs.bash = {
    enable = true;
    shellAliases = {
      ls = "eza --group-directories-first";
      ll = "eza -l --group-directories-first";
      la = "eza -la --group-directories-first";
      cat = "bat --paging=never --style=plain";
      rebuild = "sudo nixos-rebuild switch --flake ~/nixos#${host.hostname}";
      update = "nix flake update --flake ~/nixos && sudo nixos-rebuild switch --flake ~/nixos#${host.hostname}";
    };
  };
  programs.starship.enable = true;
  programs.zoxide.enable = true;
  programs.fzf.enable = true;
  programs.git = {
    enable = true;
    settings.user = {
      name = "alvarognnzz";
      email = "alvgonz.ojeda@gmail.com";
    };
  };
  # gh como gestor de credenciales de git (el config de git es de solo lectura,
  # así que `gh auth setup-git` no puede escribirlo)
  programs.gh = {
    enable = true;
    gitCredentialHelper.enable = true;
  };

  # ------------------------------------------------------------ Terminal (foot)
  # Misma config que tienes en Omarchy, con los colores del tema
  programs.foot = {
    enable = true;
    settings = {
      main = {
        term = "xterm-256color";
        font = "${c.font.mono}:size=${toString c.font.size}";
        pad = "14x14";
        initial-window-mode = "windowed";
      };
      scrollback = {
        lines = 10000;
        multiplier = 7.0;
      };
      cursor = {
        style = "block";
        blink = "no";
      };
      key-bindings = {
        clipboard-copy = "Control+Insert Control+Shift+c XF86Copy";
        primary-paste = "none";
        clipboard-paste = "Shift+Insert Control+Shift+v XF86Paste";
      };
      colors-dark = {
        foreground = c.foreground;
        background = c.background;
        selection-foreground = c.selection_foreground;
        selection-background = c.selection;
        cursor = "${c.background} ${c.bright_foreground}";

        regular0 = c.background;
        regular1 = c.red;
        regular2 = c.green;
        regular3 = c.yellow;
        regular4 = c.blue;
        regular5 = c.magenta;
        regular6 = c.cyan;
        regular7 = c.foreground;

        bright0 = c.muted;
        bright1 = c.bright_red;
        bright2 = c.bright_green;
        bright3 = c.bright_yellow;
        bright4 = c.bright_blue;
        bright5 = c.bright_magenta;
        bright6 = c.bright_cyan;
        bright7 = c.bright_foreground;
      };
    };
  };

  # ------------------------------------------------------------ fastfetch (minimal)
  programs.fastfetch = {
    enable = true;
    settings = {
      logo = {
        type = "builtin";
        source = "nixos_small";
        padding = { top = 1; right = 3; };
      };
      display = {
        separator = "  ";
        color.keys = "blue";
      };
      modules = [
        "break"
        { type = "os"; key = "os"; format = "{name} {version-id}"; }
        { type = "kernel"; key = "kr"; }
        { type = "wm"; key = "wm"; format = "{pretty-name}"; }
        { type = "shell"; key = "sh"; format = "{pretty-name}"; }
        { type = "terminal"; key = "tm"; format = "{pretty-name}"; }
        { type = "memory"; key = "mm"; format = "{used} / {total}"; }
        { type = "uptime"; key = "up"; }
        "break"
        { type = "colors"; symbol = "circle"; }
      ];
    };
  };

  # btop con el theme exportado de Omarchy
  xdg.configFile."btop/themes/omarchy.theme".source = ../assets/btop.theme;
  programs.btop = {
    enable = true;
    settings = {
      color_theme = "omarchy";
      theme_background = false;
    };
  };

  # ------------------------------------------------------------ GTK / Qt / cursor
  gtk = {
    enable = true;
    theme = {
      name = "Adwaita-dark";
      package = pkgs.gnome-themes-extra;
    };
    iconTheme = {
      name = c.iconTheme;
      package = pkgs.yaru-theme;
    };
    font = {
      name = "Noto Sans";
      size = 10;
    };
    gtk3.extraConfig.gtk-application-prefer-dark-theme = true;
    gtk4.extraConfig.gtk-application-prefer-dark-theme = true;
  };
  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    gtk-theme = "Adwaita-dark";
    icon-theme = c.iconTheme;
  };
  # Tema Qt (gtk3 + adwaita-dark) solo dentro de Hyprland: las variables van en hl.env
  # (home/hyprland.nix). No usar qt.platformTheme aquí: lo exporta a todas las sesiones y con
  # QT_QPA_PLATFORMTHEME=gtk3 kwin_wayland muere ("cannot open display") y Plasma no arranca.
  home.pointerCursor = {
    name = "Adwaita";
    package = pkgs.adwaita-icon-theme;
    size = 24;
    gtk.enable = true;
  };

  # ------------------------------------------------------------ Notificaciones (mako)
  services.mako = {
    enable = true;
    settings = {
      font = "${c.font.mono} 10";
      background-color = h.background;
      text-color = h.foreground;
      border-color = h.accent;
      progress-color = "over ${h.lighter_background}";
      border-size = 2;
      border-radius = 0;
      padding = "12";
      margin = "10";
      width = 360;
      default-timeout = 5000;
      anchor = "top-right";
    };
  };

  # ------------------------------------------------------------ Bloqueo e inactividad
  programs.hyprlock = {
    enable = true;
    settings = {
      general = {
        hide_cursor = true;
        ignore_empty_input = true;
      };
      background = [{
        path = "${host.wallpaper}";
        blur_passes = 3;
        brightness = 0.5;
      }];
      input-field = [{
        size = "600, 100";
        position = "0, 0";
        halign = "center";
        valign = "center";
        outline_thickness = 4;
        rounding = 0;
        outer_color = "rgb(${c.foreground})";
        inner_color = "rgba(${c.background}cc)";
        font_color = "rgb(${c.foreground})";
        check_color = "rgb(${c.accent})";
        fail_color = "rgb(${c.red})";
        font_family = c.font.mono;
        placeholder_text = "Contraseña";
        fail_text = "Incorrecta";
        shadow_passes = 0;
      }];
    };
  };

  services.hypridle = {
    enable = true;
    settings = {
      general = {
        lock_cmd = "pidof hyprlock || hyprlock";
        before_sleep_cmd = "loginctl lock-session";
      };
      # PC: solo suspender a los 15 min. Portátil: brillo, bloqueo y pantalla negra.
      listener = if !host.isLaptop then [
        { timeout = 900; on-timeout = "systemctl suspend"; }
      ] else [
        # 2,5 min: bajar brillo
        {
          timeout = 150;
          on-timeout = "brightnessctl -s set 10%";
          on-resume = "brightnessctl -r";
        }
        # 5 min: bloquear
        { timeout = 300; on-timeout = "loginctl lock-session"; }
        # 5,5 min: pantalla negra
        {
          timeout = 330;
          on-timeout = "brightnessctl set 0"; # al volver, el listener de arriba restaura el brillo
        }
      ];
    };
  };

  # Historial del portapapeles (SUPER + CTRL + V)
  services.cliphist.enable = true;

  # ------------------------------------------------------------ Varios
  xdg.enable = true;
  xdg.userDirs = {
    enable = true;
    createDirectories = true;
  };
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = "chromium-browser.desktop";
      "x-scheme-handler/http" = "chromium-browser.desktop";
      "x-scheme-handler/https" = "chromium-browser.desktop";
      "application/pdf" = "org.gnome.Papers.desktop";
      "inode/directory" = "org.gnome.Nautilus.desktop";
      "image/png" = "imv.desktop";
      "image/jpeg" = "imv.desktop";
      "video/mp4" = "mpv.desktop";
    };
  };

  programs.home-manager.enable = true;
}
