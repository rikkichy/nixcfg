{ config, lib, pkgs, ... }:

let
  eac = pkgs.cachyos-eac;
  eacSystem = config.specialisation.eac.configuration;
in
{
  specialisation.eac.configuration = {
    boot.kernelPackages = lib.mkForce ((pkgs.linuxPackagesFor eac.kernel).extend (_: _: {
      inherit (config.boot.kernelPackages) cpupower;
    }));
    hardware.nvidia.package = lib.mkForce (config.hardware.nvidia.package // { open = eac.nvidiaOpen; });
    programs.obs-studio.enableVirtualCamera = lib.mkForce false;
    security.lsm = [ "lockdown" "integrity" ];
    boot.kernelParams = [
      "lockdown=integrity"
      "intel_iommu=on"
      "module.sig_enforce=1"
      "sysctl.kernel.kexec_load_disabled=1"
    ];
  };

  assertions = [{
    assertion = eac.nvidiaOpen.version == config.hardware.nvidia.package.version;
    message = "CachyOS EAC NVIDIA modules ${eac.nvidiaOpen.version} do not match the NVIDIA userspace driver ${config.hardware.nvidia.package.version}.";
  }];

  boot.loader.limine = lib.mkIf (config.specialisation ? eac) {
    additionalFiles = {
      "EFI/nixos-eac/systemd-bootx64.efi" = "${eac.systemdBoot}/systemd-bootx64.efi";
      "EFI/nixos-eac/vmlinuz" = "${eacSystem.boot.kernelPackages.kernel}/bzImage";
      "EFI/nixos-eac/initrd" = "${eacSystem.system.build.initialRamdisk}/${eacSystem.system.boot.loader.initrdFile}";
      "loader/loader.conf" = pkgs.writeText "loader.conf" ''
        default nixos-eac.conf
        timeout 0
        editor no
      '';
      "loader/entries/nixos-eac.conf" = pkgs.writeText "nixos-eac.conf" ''
        title NixOS EAC
        linux /EFI/nixos-eac/vmlinuz
        initrd /EFI/nixos-eac/initrd
        options init=${eacSystem.system.build.toplevel}/init ${toString eacSystem.boot.kernelParams}
      '';
    };
    secureBoot.signAdditionalFiles.skip = [ "EFI/nixos-eac/systemd-bootx64.efi" "EFI/nixos-eac/vmlinuz" ];
  };

  programs.nix-ld.enable = true;

  environment.systemPackages = [ eac.ca pkgs.efibootmgr ];
}
