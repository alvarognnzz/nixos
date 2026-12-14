# Sistema: solo lo propio del PC (CPU Intel, GPU AMD + iGPU Intel). Lo común está en ../../modules/common.nix
{ lib, ... }:

{
  imports = [
    ./hardware-configuration.nix # lo genera install.sh en esta máquina
    ./luks.nix # cifrado de disco, si lo elegiste en el instalador (lo rellena install.sh)
  ];

  # GPU AMD presente en este equipo: amdgpu viene en el kernel y Mesa en
  # hardware.graphics (common.nix). Cargarlo en el initrd da resolución nativa
  # desde el arranque.
  hardware.amdgpu.initrd.enable = true;

  # Sobremesa: perfiles de energía estándar (el portátil usa auto-cpufreq)
  services.power-profiles-daemon.enable = true;

  programs.steam.enable = false; # pon true si quieres Steam

  # ---------------------------------------------------------------- KDE Plasma
  # Solo en el PC: Plasma 6 además de Hyprland (el portátil sigue solo con Hyprland).
  # SDDM sustituye a greetd/tuigreet aquí y deja elegir sesión: Plasma o Hyprland (uwsm).
  services.desktopManager.plasma6.enable = true;
  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
  };
  services.displayManager.defaultSession = "plasma";
  services.greetd.enable = lib.mkForce false;
  # Desbloquear gnome-keyring al entrar también desde SDDM (lo usan las apps en Hyprland)
  security.pam.services.sddm.enableGnomeKeyring = true;
}
