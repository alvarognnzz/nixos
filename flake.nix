{
  description = "NixOS de alvarognnzz: Hyprland + Quickshell + rofi, tema Wallhaven E86y2k (de Omarchy)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, home-manager, ... }:
    let
      # ---- Común a todas las máquinas ---------------------------------------
      vars = {
        username = "alvarognnzz";
        fullName = "Alvaro";
        timezone = "Europe/Madrid";
        locale = "en_US.UTF-8";
        extraLocale = "es_ES.UTF-8";
        keymap = "es";
      };
      # ------------------------------------------------------------------------

      theme = import ./theme/colors.nix;
      system = "x86_64-linux";

      # Valores por defecto de cada máquina; hosts/<nombre>/host.nix los sobrescribe
      hostDefaults = name: {
        hostname = name;
        isLaptop = false;
        cpu = "amd";                 # "amd" | "intel" (microcódigo)
        bootloader = "systemd-boot"; # "systemd-boot" (UEFI) | "grub" (BIOS/legacy)
        grubDevice = null;           # p. ej. "/dev/nvme0n1" cuando bootloader = "grub"
        wallpaper = theme.wallpaper;
        monitors = [ ];
        keymap = vars.keymap;        # distribución de teclado (Hyprland y consola)
        xkbLayout = null;            # solo Hyprland, si difiere de keymap (p. ej. "eu" = EurKEY)
      };

      # Una máquina = módulos comunes + hosts/<nombre>/ + home-manager.
      # `host` llega a todos los módulos (sistema y home) como argumento.
      mkHost = name:
        let host = hostDefaults name // import ./hosts/${name}/host.nix;
        in nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit vars theme host; };
          modules = [
            ./modules/common.nix
            ./hosts/${name}/configuration.nix

            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.backupFileExtension = "hm-backup";
              home-manager.extraSpecialArgs = { inherit vars theme host; };
              home-manager.users.${vars.username} = import ./home;
            }
          ];
        };
    in
    {
      # El nombre de cada entrada = carpeta en hosts/ = hostname de la máquina,
      # así `nixos-rebuild switch --flake ~/nixos` elige la correcta solo.
      nixosConfigurations = {
        laptop = mkHost "laptop";
        pc = mkHost "pc";
      };
    };
}
