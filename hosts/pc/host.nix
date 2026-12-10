# Valores propios del PC de sobremesa (AMD). Ver hosts/laptop/host.nix.
{
  hostname = "pc";
  isLaptop = false;

  # install.sh la sustituye por la del instalador de NixOS de esta máquina.
  stateVersion = "26.11";

  wallpaper = ../../assets/wallpaper.jpg;

  # Vacío = cada pantalla en su modo preferido, colocadas automáticamente.
  # Rellénalo tras instalar, con los nombres de `hyprctl monitors`. Ejemplo:
  #   { output = "DP-1";     mode = "2560x1440@165"; position = "0x0";    scale = 1; }
  #   { output = "HDMI-A-1"; mode = "1920x1080@60";  position = "2560x0"; scale = 1; }
  monitors = [ ];
}
