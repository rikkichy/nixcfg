{ config, inputs, lib, pkgs, utils, ... }:

let
  requiredMounts = inInitrd:
    map
      (entry: "${utils.escapeSystemdPath "${lib.optionalString inInitrd "/sysroot"}${entry.directory}"}.mount")
      (lib.filter
        (entry: entry.inInitrd == inInitrd && entry.how == "bindmount")
        config.preservation.preserveAt."/persist".directories);
in

{
  imports = [ inputs.preservation.nixosModules.preservation ];

  boot.tmp = {
    useTmpfs = true;
    tmpfsSize = "50%";
  };

  fileSystems = {
    "/" = {
      device = "tmpfs";
      fsType = "tmpfs";
      options = [ "mode=0755" "size=4G" ];
    };
    "/persist".neededForBoot = true;
    "/nix" = {
      device = "/persist/nix";
      fsType = "none";
      options = [ "bind" "x-gvfs-hide" "X-fstrim.notrim" ];
      neededForBoot = true;
    };
    "/home" = {
      device = "/persist/home";
      fsType = "none";
      options = [ "bind" "x-gvfs-hide" "X-fstrim.notrim" ];
      neededForBoot = true;
    };
  };

  system.activationScripts.impermanenceRoot.text = ''
    if [ "$(stat -f -c %T /)" != "tmpfs" ]; then
      echo "Refusing live impermanence conversion; use the offline desktop conversion procedure." >&2
      exit 1
    fi
  '';

  preservation = {
    enable = true;
    preserveAt."/persist" = {
      commonMountOptions = [ "x-gvfs-hide" ];
      directories = [
        { directory = "/etc/nix"; user = "root"; group = "root"; mode = "0755"; inInitrd = true; }
        { directory = "/var/lib/nixos"; user = "root"; group = "root"; mode = "0755"; inInitrd = true; }
        { directory = "/var/lib/userborn"; user = "root"; group = "root"; mode = "0755"; inInitrd = true; }
        { directory = "/var/lib/systemd"; user = "root"; group = "root"; mode = "0755"; inInitrd = true; }
        { directory = "/root"; user = "root"; group = "root"; mode = "0700"; }
        { directory = "/etc/nixos"; user = "ri"; group = "users"; mode = "0755"; }
        { directory = "/etc/mihomo"; user = "root"; group = "root"; mode = "0700"; }
        { directory = "/etc/NetworkManager/system-connections"; user = "root"; group = "root"; mode = "0700"; }
        { directory = "/var/lib/NetworkManager"; user = "-"; group = "-"; mode = "-"; }
        { directory = "/var/lib/bluetooth"; user = "root"; group = "root"; mode = "0700"; }
        { directory = "/var/lib/sbctl"; user = "root"; group = "root"; mode = "0700"; }
        { directory = "/var/lib/tailscale"; user = "root"; group = "root"; mode = "0700"; }
        { directory = "/var/lib/easyanticheat_eos"; user = "-"; group = "-"; mode = "-"; }
        { directory = "/usr/local/bin"; user = "root"; group = "root"; mode = "0755"; }
        { directory = "/usr/lib/systemd/system"; user = "root"; group = "root"; mode = "0755"; inInitrd = true; }
        { directory = "/var/lib/private"; user = "root"; group = "root"; mode = "0700"; }
        { directory = "/var/lib/docker"; user = "-"; group = "-"; mode = "-"; }
        { directory = "/var/lib/waydroid"; user = "-"; group = "-"; mode = "-"; }
        { directory = "/var/lib/fwupd"; user = "-"; group = "-"; mode = "-"; }
        { directory = "/var/etc/fwupd"; user = "-"; group = "-"; mode = "-"; }
        { directory = "/var/cache/fwupd"; user = "-"; group = "-"; mode = "-"; }
        { directory = "/var/lib/xfsprogs"; user = "root"; group = "root"; mode = "0700"; }
        { directory = "/var/log"; user = "-"; group = "-"; mode = "-"; }
      ];
      files = [
        {
          file = "/etc/machine-id";
          how = "symlink";
          inInitrd = true;
          configureParent = true;
        }
        {
          file = "/etc/u2f-mappings";
          how = "symlink";
        }
      ];
    };
  };

  boot.initrd.systemd.tmpfiles.settings.preservation."/sysroot/persist/etc/machine-id".f = {
    user = "root";
    group = "root";
    mode = "0444";
    argument = "uninitialized";
  };
  systemd.services.systemd-machine-id-commit = {
    unitConfig.ConditionPathIsMountPoint = [ "" "/persist/etc/machine-id" ];
    serviceConfig.ExecStart = [
      ""
      "${pkgs.systemd}/bin/systemd-machine-id-setup --commit --root /persist"
    ];
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/waydroid/waydroid-nvidia 0755 root root -"
    "L+ /var/lib/waydroid-nvidia - - - - /var/lib/waydroid/waydroid-nvidia"
  ];

  services.userborn = {
    enable = true;
    passwordFilesLocation = "/persist/etc";
  };

  boot.initrd.systemd.targets.initrd-preservation = {
    requiredBy = [ "initrd.target" ];
    requires = requiredMounts true;
  };
  systemd.targets.preservation = {
    requiredBy = [ "sysinit.target" ];
    requires = requiredMounts false;
  };
}
