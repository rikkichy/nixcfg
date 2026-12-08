{ config, lib, pkgs, nixcfgPath, ... }:

let
  openbot = pkgs.callPackage ../../pkgs/openbot { };
  owner = config.users.users.ri;
  vaultParent = "${owner.home}/vaults";
  vault = "${vaultParent}/Obsidian";
  vaultView = "/run/openbot-vault";
  vaultReady = "${vault}/.obsidian";
  nixcfgView = "/run/openbot-nixcfg";
  nixcfgReady = "${nixcfgPath}/.git";
  agentViewService = { description, what, where, ready, options }:
    let
      opts = lib.concatStringsSep "," ([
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
    in
    {
      inherit description;
      after = [ "systemd-tmpfiles-setup.service" ];
      partOf = [ "docker-openbot-server.service" ];
      unitConfig.ConditionPathIsDirectory = ready;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStartPre = "${pkgs.coreutils}/bin/install -d -m 0700 ${lib.escapeShellArg where}";
        ExecStart = "${pkgs.bindfs}/bin/bindfs -o ${lib.escapeShellArg opts} ${lib.escapeShellArg what} ${lib.escapeShellArg where}";
        ExecStop = "${pkgs.util-linux}/bin/umount ${lib.escapeShellArg where}";
      };
    };
in
{
  environment.systemPackages = [ pkgs.obsidian-headless ];

  systemd.tmpfiles.rules = [
    "d ${vaultParent} 0700 ${owner.name} ${owner.group} -"
    "d ${vault} 0700 ${owner.name} ${owner.group} -"
  ];

  systemd.services.obsidian-sync = {
    description = "Continuous Obsidian vault sync";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" "mihomo.service" ];
    onFailure = [ "notify-failure@%n.service" ];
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

  systemd.services.openbot-vault-view = agentViewService {
    description = "Writable Obsidian vault view for OpenBot";
    what = vault;
    where = vaultView;
    ready = vaultReady;
    options = [
      "perms=0000:u+rwD"
      "create-with-perms=0000:u+rwD"
    ];
  };

  systemd.services.openbot-nixcfg-view = agentViewService {
    description = "Writable configuration checkout view for OpenBot";
    what = nixcfgPath;
    where = nixcfgView;
    ready = nixcfgReady;
    options = [
      "chmod-allow-x"
      "create-with-perms=og-w"
    ];
  };

  systemd.paths.obsidian-vault-ready = {
    description = "Start Obsidian sync and OpenBot once vault is initialized";
    wantedBy = [ "multi-user.target" ];
    pathConfig = {
      PathExists = vaultReady;
      Unit = "obsidian-vault-ready.service";
    };
  };

  systemd.services.obsidian-vault-ready = {
    description = "Trigger Obsidian sync and OpenBot startup";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.systemd}/bin/systemctl start --no-block obsidian-sync.service docker-openbot-server.service";
    };
  };

  virtualisation.oci-containers = {
    backend = "docker";
    containers.openbot-server = {
      inherit (openbot) image;
      volumes = [ "openbot-server-data:/data" ];
      tmpFs."/vault/.obsidian" = [ "ro" "nodev" "nosuid" "noexec" "mode=000" ];
      extraOptions = [
        "--security-opt=seccomp=${openbot.seccomp}"
        "--security-opt=no-new-privileges:true"
        "--pids-limit=512"
        "--memory=4g"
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
    bindsTo = [ "openbot-vault-view.service" "openbot-nixcfg-view.service" ];
    after = [ "openbot-vault-view.service" "openbot-nixcfg-view.service" "mihomo.service" ];
    onFailure = [ "notify-failure@%n.service" ];
    unitConfig.ConditionPathIsDirectory = [ vaultReady nixcfgReady ];
  };
}
