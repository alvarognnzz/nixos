# Sistema (nivel root) común a todas las máquinas.
# Lo específico de cada una está en ../hosts/<nombre>/configuration.nix
# El escritorio y los dotfiles están en ../home
{ pkgs, lib, vars, host, ... }:

{
  # ---------------------------------------------------------------- Arranque
  # UEFI (systemd-boot) por defecto; las máquinas con arranque BIOS/legacy
  # ponen `bootloader = "grub"` y `grubDevice` en hosts/<host>/host.nix.
  boot.loader.systemd-boot.enable = host.bootloader == "systemd-boot";
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = host.bootloader == "systemd-boot";

  boot.loader.grub = lib.mkIf (host.bootloader == "grub") {
    enable = true;
    device = host.grubDevice;
    useOSProber = true;
  };

  # Kernel reciente (hardware AMD nuevo en ambas máquinas)
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # ---------------------------------------------------------------- Hardware
  hardware.enableRedistributableFirmware = true;
  hardware.cpu.amd.updateMicrocode = host.cpu == "amd";
  hardware.cpu.intel.updateMicrocode = host.cpu == "intel";
  hardware.graphics = {
    enable = true;
    enable32Bit = true; # Steam / wine / juegos
  };
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };
  services.blueman.enable = true;

  services.upower.enable = true; # batería en la barra (portátil y dispositivos bluetooth)
  services.fwupd.enable = true;
  services.fstrim.enable = true;
  zramSwap.enable = true;

  # ---------------------------------------------------------------- Red
  networking.hostName = host.hostname;
  networking.networkmanager.enable = true;
  networking.firewall.enable = true;

  # ---------------------------------------------------------------- Idioma / hora
  time.timeZone = vars.timezone;
  i18n.defaultLocale = vars.locale;
  i18n.extraLocaleSettings = {
    LC_TIME = vars.extraLocale;
    LC_MONETARY = vars.extraLocale;
    LC_MEASUREMENT = vars.extraLocale;
    LC_PAPER = vars.extraLocale;
  };
  console.keyMap = vars.keymap;

  # ---------------------------------------------------------------- Usuario
  users.users.${vars.username} = {
    isNormalUser = true;
    description = vars.fullName;
    extraGroups = [ "wheel" "networkmanager" "video" "audio" "input" "docker" ];
    shell = pkgs.bash;
    # Contraseña: la que pusiste en el instalador se conserva.
    # Si creas el usuario nuevo, ponle una con `sudo passwd alvarognnzz`.
  };
  security.sudo.wheelNeedsPassword = true;

  # ---------------------------------------------------------------- Escritorio
  programs.hyprland = {
    enable = true;
    withUWSM = true; # igual que Omarchy: Hyprland gestionado por systemd
    xwayland.enable = true;
  };

  # Pantalla de login en modo texto, minimalista, que arranca Hyprland
  services.greetd = {
    enable = true;
    settings.default_session = {
      command = "${pkgs.tuigreet}/bin/tuigreet --time --remember --asterisks --cmd 'uwsm start hyprland-uwsm.desktop'";
      user = "greeter";
    };
  };

  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
  };

  security.polkit.enable = true;
  security.pam.services.hyprlock = { };
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.greetd.enableGnomeKeyring = true;

  services.gvfs.enable = true; # papelera, USB, MTP en Nautilus
  services.udisks2.enable = true;
  programs.dconf.enable = true;

  # Sonido
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  # Impresoras
  services.printing.enable = true;

  # ---------------------------------------------------------------- Fuentes
  fonts.packages = with pkgs; [
    nerd-fonts.jetbrains-mono
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
    liberation_ttf
    font-awesome
  ];
  fonts.fontconfig.defaultFonts = {
    monospace = [ "JetBrainsMono Nerd Font" ];
    emoji = [ "Noto Color Emoji" ];
  };

  # ---------------------------------------------------------------- Programas del sistema
  nixpkgs.config.allowUnfree = true;

  environment.systemPackages = with pkgs; [
    git
    curl
    wget
    vim
    unzip
    zip
    zstd
    rsync
    pciutils
    usbutils
    file
    tree
  ];

  # Electron/Chromium en Wayland nativo
  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  virtualisation.docker.enable = true;
  programs.nix-ld.enable = true; # binarios precompilados (mise, VS Code extensions, etc.)

  # ---------------------------------------------------------------- Nix
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;
    trusted-users = [ "root" vars.username ];
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  # Versión con la que se instaló cada máquina (en hosts/<nombre>/host.nix). NO la cambies.
  system.stateVersion = host.stateVersion;
}
