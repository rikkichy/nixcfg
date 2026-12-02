{ config, lib, pkgs, utils, ... }:

let
  openbot = pkgs.callPackage ../../pkgs/openbot { };
  vaultOwner = config.users.users.ri;
  vaultParent = "${vaultOwner.home}/vaults";
  vault = "${vaultParent}/Obsidian";
  vaultView = "/run/openbot-vault";
  vaultMount = "${utils.escapeSystemdPath vaultView}.mount";
  vaultReady = "${vault}/.obsidian";
in
{
  nixpkgs.config.allowUnfreePredicate = pkg: lib.getName pkg == "obsidian-headless";
  environment.systemPackages = [ pkgs.obsidian-headless ];
  system.fsPackages = [ pkgs.bindfs ];

  systemd.tmpfiles.rules = [
    "d ${vaultParent} 0700 ${vaultOwner.name} ${vaultOwner.group} -"
    "d ${vault} 0700 ${vaultOwner.name} ${vaultOwner.group} -"
  ];

  systemd.services.obsidian-sync = {
    description = "Continuous Obsidian vault sync";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" "mihomo.service" ];
    unitConfig.ConditionPathIsDirectory = vaultReady;
    environment.HOME = vaultOwner.home;
    serviceConfig = {
      User = vaultOwner.name;
      WorkingDirectory = vault;
      ExecStart = "${lib.getExe pkgs.obsidian-headless} sync --path ${vault} --continuous";
      Restart = "always";
      RestartSec = "10s";
      UMask = "0077";
    };
  };

  systemd.mounts = [
    {
      description = "Writable Obsidian vault view for OpenBot";
      what = vault;
      where = vaultView;
      type = "fuse.bindfs";
      options = lib.concatStringsSep "," [
        "rw"
        "nodev"
        "nosuid"
        "noexec"
        "nosymfollow"
        "force-user=1000"
        "force-group=1000"
        "perms=0000:u+rwD"
        "create-for-user=${vaultOwner.name}"
        "create-for-group=${vaultOwner.group}"
        "create-with-perms=0000:u+rwD"
        "chmod-deny"
        "chown-deny"
        "chgrp-deny"
        "xattr-none"
      ];
      after = [ "systemd-tmpfiles-setup.service" ];
      unitConfig.ConditionPathIsDirectory = vaultReady;
      mountConfig.DirectoryMode = "0700";
    }
  ];

  virtualisation.oci-containers = {
    backend = "docker";
    containers.openbot-server = {
      inherit (openbot) image;
      volumes = [ "openbot-server-data:/data" ];
      tmpFs."/vault/.obsidian" = [ "ro" "nodev" "nosuid" "noexec" "mode=000" ];
      extraOptions = [
        "--security-opt=seccomp=${openbot.seccomp}"
        "--security-opt=no-new-privileges:true"
        "--shm-size=1g"
        "--stop-timeout=60"
        "--add-host=analytics.openbot.run:0.0.0.0"
        "--mount=type=bind,source=${vaultView},target=/vault,bind-recursive=disabled"
        "--mount=type=bind,source=${openbot.asar},target=/opt/OpenBot/app/resources/app.asar,readonly"
      ];
    };
  };

  systemd.services.docker-openbot-server = {
    bindsTo = [ vaultMount ];
    after = [ vaultMount "mihomo.service" ];
    unitConfig.ConditionPathIsDirectory = vaultReady;
  };
}
