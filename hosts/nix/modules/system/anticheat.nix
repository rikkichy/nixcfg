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
    hardware.nvidia.package = lib.mkForce (eac.nvidiaUserspace // {
      open = eac.nvidiaOpen;
      mod = null;
    });
    assertions = [{
      assertion = eac.nvidiaOpen.version == eacSystem.hardware.nvidia.package.version;
      message = "CachyOS EAC NVIDIA modules ${eac.nvidiaOpen.version} do not match the EAC NVIDIA userspace driver ${eacSystem.hardware.nvidia.package.version}.";
    }];
    programs.obs-studio.enableVirtualCamera = lib.mkForce false;
    security.lsm = [ "lockdown" "integrity" ];
    boot.kernelParams = [
      "lockdown=integrity"
      "intel_iommu=on"
      "module.sig_enforce=1"
      "sysctl.kernel.kexec_load_disabled=1"
    ];
  };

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
    extraInstallCommands = with pkgs; ''
      ca=${eac.ca}/share/cachyos-eac/cachyos-eac-ca.der
      db=/sys/firmware/efi/efivars/db-d719b2cb-3d3a-4596-a3bc-dad00e67656f
      enrolled() {
        ${lib.getExe config.boot.loader.limine.secureBoot.sbctl} list-enrolled-keys --json \
          | ${lib.getExe jq} -e --arg ca "$(${coreutils}/bin/base64 -w0 "$ca")" '.DB | any(.Raw == $ca)' > /dev/null
      }
      if ! enrolled; then
        echo "appending the CachyOS EAC CA to db..."
        ${e2fsprogs}/bin/chattr -i "$db"
        trap '${e2fsprogs}/bin/chattr +i "$db"' EXIT
        ${efitools}/bin/efi-updatevar -a -g "$(${coreutils}/bin/cat /var/lib/sbctl/GUID)" \
          -k /var/lib/sbctl/keys/KEK/KEK.key -c "$ca" db
        ${e2fsprogs}/bin/chattr +i "$db"
        trap - EXIT
        enrolled
      fi

      if [[ $(${lib.getExe efibootmgr}) != *" NixOS EAC"* ]]; then
        echo "creating the NixOS EAC firmware boot entry..."
        esp=$(${util-linux}/bin/findmnt -no SOURCE ${config.boot.loader.efi.efiSysMountPoint})
        ${lib.getExe efibootmgr} --quiet --create-only --label "NixOS EAC" \
          --disk "/dev/$(${util-linux}/bin/lsblk -no PKNAME "$esp")" \
          --part "$(${coreutils}/bin/cat "/sys/class/block/$(${coreutils}/bin/basename "$esp")/partition")" \
          --loader '\EFI\nixos-eac\systemd-bootx64.efi'
      fi

      entries=$(${lib.getExe efibootmgr})
      eac=$(${gnused}/bin/sed -n 's/^Boot\([0-9A-F]\{4\}\)\*\{0,1\} NixOS EAC.*/\1/p' <<< "$entries")
      eac=''${eac%%$'\n'*}
      order=$(${gnused}/bin/sed -n 's/^BootOrder: //p' <<< "$entries")
      if [[ ,$order, != *,$eac,* ]]; then
        echo "appending the NixOS EAC entry to the firmware boot order..."
        ${lib.getExe efibootmgr} --quiet --bootorder "''${order:+$order,}$eac"
      fi
    '';
    extraConfig = ''
      default_entry: NixOS EAC
    '';
    extraEntries = ''
      /NixOS EAC
          protocol: efi_boot_entry
          entry: NixOS EAC
    '';
  };

  programs.nix-ld.enable = true;

  environment.systemPackages = [ pkgs.efibootmgr ];
}
