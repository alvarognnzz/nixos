# Valores propios del PC de sobremesa (Intel + GPU AMD). Ver hosts/laptop/host.nix.
{
  hostname = "pc";
  isLaptop = false;

  # Esta máquina arranca en modo BIOS/legacy (no UEFI) desde un único disco
  # ext4 con GRUB en /dev/nvme0n1. No hay partición /boot ni cifrado LUKS.
  bootloader = "grub";
  grubDevice = "/dev/nvme0n1";
  cpu = "intel";

  # install.sh la sustituye por la del instalador de NixOS de esta máquina.
  stateVersion = "26.11";

  wallpaper = ../../assets/wallpaper.jpg;

  # Vacío = cada pantalla en su modo preferido, colocadas automáticamente.
  # Rellénalo tras instalar, con los nombres de `hyprctl monitors`. Ejemplo:
  #   { output = "DP-1";     mode = "2560x1440@165"; position = "0x0";    scale = 1; }
  #   { output = "HDMI-A-1"; mode = "1920x1080@60";  position = "2560x0"; scale = 1; }
  # `workspaces` (opcional): escritorios fijos en esa pantalla; el primero es el inicial.
  # 1080p a la izquierda; 2K a 165 Hz y 125 % en el centro (2560/1.25 = 2048x1152 lógicos).
  monitors = [
    { output = "HDMI-A-1"; mode = "1920x1080@60";  position = "0x0";    scale = 1;    workspaces = [ 6 7 8 9 10 ]; }
    { output = "DP-2";     mode = "2560x1440@165"; position = "1920x0"; scale = 1.25; workspaces = [ 1 2 3 4 5 ]; }
  ];

  # Distribución de teclado (Hyprland y consola). Por defecto, la de vars en flake.nix.
  keymap = "us";
  # EurKEY en Hyprland (AltGr+n = ñ, AltGr+' y vocal = tilde). La consola sigue en "us".
  xkbLayout = "eu";
}
