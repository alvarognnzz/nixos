# Rofi: lanzador de apps (SUPER + SPACE), con los colores del tema
{ pkgs, theme, ... }:

let
  h = theme.hex;
in
{
  home.packages = [ pkgs.rofi ];

  xdg.configFile."rofi/config.rasi".text = ''
    configuration {
      modi: "drun,run";
      show-icons: true;
      icon-theme: "${theme.iconTheme}";
      terminal: "foot";
      drun-display-format: "{name}";
      display-drun: "";
      display-run: "";
      display-dmenu: "";
      font: "${theme.font.mono} 11";
      matching: "fuzzy";
      sort: true;
      sorting-method: "fzf";
    }

    @theme "theme"
  '';

  xdg.configFile."rofi/theme.rasi".text = ''
    * {
      bg:       ${h.background};
      bg-alt:   ${h.lighter_background};
      fg:       ${h.foreground};
      fg-dim:   ${h.dark_foreground};
      muted:    ${h.muted};
      accent:   ${h.accent};

      background-color: transparent;
      text-color: @fg;
      margin: 0;
      padding: 0;
      spacing: 0;
    }

    window {
      width: 560px;
      location: center;
      anchor: center;
      background-color: @bg;
      border: 2px solid;
      border-color: @accent;
      border-radius: 0;
    }

    mainbox {
      padding: 14px;
      spacing: 12px;
      children: [ inputbar, listview ];
    }

    inputbar {
      padding: 10px 12px;
      spacing: 10px;
      background-color: @bg-alt;
      children: [ prompt, entry ];
    }

    prompt { text-color: @accent; }

    entry {
      placeholder: "Buscar…";
      placeholder-color: @muted;
      cursor: text;
    }

    listview {
      lines: 8;
      columns: 1;
      fixed-height: true;
      scrollbar: false;
      spacing: 2px;
    }

    element {
      padding: 8px 12px;
      spacing: 12px;
      text-color: @fg-dim;
    }

    element normal.normal,
    element alternate.normal {
      background-color: transparent;
    }

    element selected.normal {
      background-color: @bg-alt;
      text-color: @fg;
      border: 0 0 0 2px;
      border-color: @fg;
    }

    element-icon {
      size: 22px;
      vertical-align: 0.5;
    }

    element-text {
      text-color: inherit;
      vertical-align: 0.5;
    }

    message {
      padding: 8px;
      background-color: @bg-alt;
    }

    textbox { text-color: @fg; }
  '';
}
