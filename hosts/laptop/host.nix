# Valores propios del portátil (Lenovo Yoga, Ryzen AI 350 / Radeon 860M).
# Los lee todo el sistema como `host.<campo>`; los que falten salen de
# hostDefaults en flake.nix.
{
  hostname = "laptop";
  isLaptop = true;

  # Versión de NixOS con la que se instaló ESTA máquina. No la cambies.
  stateVersion = "26.11";

  # Fondo de pantalla (Hyprland y hyprlock). Por defecto, el del tema.
  wallpaper = ../../assets/wallpaper.jpg;

  # Pantallas para Hyprland. Las no listadas usan "preferred / auto".
  # Nombres: `hyprctl monitors`.
  monitors = [
    { output = "eDP-1"; mode = "2880x1800@120"; position = "0x0"; scale = 2; }
  ];
}
