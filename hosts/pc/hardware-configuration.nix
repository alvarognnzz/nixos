# MARCADOR DE POSICIÓN: install.sh lo sobrescribe en el PC con
# `nixos-generate-config --show-hardware-config`. No instales con este archivo:
# los discos de abajo no existen. Solo sirve para que el flake evalúe.
{ lib, modulesPath, ... }:

{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot.initrd.availableKernelModules = [ "nvme" "xhci_pci" "ahci" "usb_storage" "sd_mod" ];
  boot.kernelModules = [ "kvm-amd" ];

  fileSystems."/" = { device = "/dev/disk/by-label/PLACEHOLDER-root"; fsType = "ext4"; };
  fileSystems."/boot" = { device = "/dev/disk/by-label/PLACEHOLDER-boot"; fsType = "vfat"; };

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
