{ config, lib, pkgs, utils, nixcfgPath, ... }:

let
  openbot = pkgs.callPackage ../../pkgs/openbot { };
  owner = config.users.users.ri;
  vaultParent = "${owner.home}/vaults";
  vault = "${vaultParent}/Obsidian";
  vaultView = "/run/openbot-vault";
  vaultReady = "${vault}/.obsidian";
  nixcfgView = "/run/openbot-nixcfg";
  nixcfgReady = "${nixcfgPath}/.git";
  mountUnit = path: "${utils.escapeSystemdPath path}.mount";
  agentView = { description, what, where, ready, options }: {
    inherit description what where;
    type = "fuse.bindfs";
    options = lib.concatStringsSep "," ([
      "rw"
      "nodev"
      "nosuid"
      "noexec"
      "nosymfollow"
      "force-user=1000"
      "force-group=1000"
      "create-for-user=${owner.name}"
      "create-for-group=${owner.group}"
      "chmod-deny"
      "chown-deny"
      "chgrp-deny"
      "xattr-none"
    ] ++ options);
    after = [ "systemd-tmpfiles-setup.service" ];
    unitConfig.ConditionPathIsDirectory = ready;
    mountConfig.DirectoryMode = "0700";
  };
in
{
  nixpkgs.config.allowUnfreePredicate = pkg: lib.getName pkg == "obsidian-headless";
  environment.systemPackages = [ pkgs.obsidian-headless ];
  system.fsPackages = [ pkgs.bindfs ];

  systemd.tmpfiles.rules = [
    "d ${vaultParent} 0700 ${owner.name} ${owner.group} -"
    "d ${vault} 0700 ${owner.name} ${owner.group} -"
  ];

  systemd.services.obsidian-sync = {
    description = "Continuous Obsidian vault sync";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" "mihomo.service" ];
    unitConfig.ConditionPathIsDirectory = vaultReady;
    environment.HOME = owner.home;
    serviceConfig = {
      User = owner.name;
      WorkingDirectory = vault;
      ExecStart = "${lib.getExe pkgs.obsidian-headless} sync --path ${vault} --continuous";
      Restart = "always";
      RestartSec = "10s";
      UMask = "0077";
    };
  };

  systemd.mounts = [
    (agentView {
      description = "Writable Obsidian vault view for OpenBot";
      what = vault;
      where = vaultView;
      ready = vaultReady;
      options = [
        "perms=0000:u+rwD"
        "create-with-perms=0000:u+rwD"
      ];
    })
    (agentView {
      description = "Writable configuration checkout view for OpenBot";
      what = nixcfgPath;
      where = nixcfgView;
      ready = nixcfgReady;
      options = [
        "chmod-allow-x"
        "create-with-perms=og-w"
      ];
    })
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
        "--mount=type=bind,source=${nixcfgView},target=/nixcfg,bind-recursive=disabled"
        "--mount=type=bind,source=${nixcfgView}/.git,target=/nixcfg/.git,readonly,bind-recursive=disabled"
        "--mount=type=bind,source=${openbot.asar},target=/opt/OpenBot/app/resources/app.asar,readonly"
      ];
    };
  };

  systemd.services.docker-openbot-server = {
    bindsTo = [ (mountUnit vaultView) (mountUnit nixcfgView) ];
    after = [ (mountUnit vaultView) (mountUnit nixcfgView) "mihomo.service" ];
    unitConfig.ConditionPathIsDirectory = [ vaultReady nixcfgReady ];
  };
}
