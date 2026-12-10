# Sistema: solo lo propio del portátil. Lo común está en ../../modules/common.nix
{ pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix # lo genera install.sh en esta máquina
    ./luks.nix # cifrado de disco, si lo elegiste en el instalador (lo rellena install.sh)
  ];

  # Suspensión: este Yoga solo tiene s2idle (no hay S3 en la BIOS). El wifi MT7925
  # a veces cuelga el resume y el portátil no despierta al abrir la tapa. Arreglo:
  # descargar el driver antes de dormir, recargarlo al despertar, y sin ASPM.
  boot.extraModprobeConfig = ''
    options mt7925e disable_aspm=1
  '';
  powerManagement.powerDownCommands = ''
    ${pkgs.kmod}/bin/modprobe -r mt7925e || true
  '';
  powerManagement.resumeCommands = ''
    ${pkgs.kmod}/bin/modprobe mt7925e || true
  '';

  # Gestión de energía: auto-cpufreq (incompatible con power-profiles-daemon)
  services.power-profiles-daemon.enable = false;
  services.auto-cpufreq = {
    enable = true;
    settings = {
      battery = {
        governor = "powersave";
        energy_performance_preference = "power";
        turbo = "never";
      };
      charger = {
        governor = "performance";
        energy_performance_preference = "performance";
        turbo = "auto";
      };
    };
  };

  # Cerrar la tapa apaga el equipo (con o sin cargador / monitor externo)
  services.logind.settings.Login = {
    HandleLidSwitch = "poweroff";
    HandleLidSwitchExternalPower = "poweroff";
    HandleLidSwitchDocked = "poweroff";
  };

  programs.steam.enable = false; # pon true si quieres Steam
}
