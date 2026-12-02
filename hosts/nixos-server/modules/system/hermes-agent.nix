{ config, inputs, lib, pkgs, utils, ... }:

let
  hermes = inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.messaging;
  stateDir = "/var/lib/hermes";
  workspace = "/var/lib/hermes-workspace";
  secretsFile = "/etc/hermes/gateway.env";
  obsidianSync = config.systemd.services.obsidian-sync.serviceConfig;
  vaultOwner = config.users.users.${obsidianSync.User};
  vaultView = "/run/hermes-obsidian";
  vaultGroup = "hermes-obsidian";
  vaultMount = "${utils.escapeSystemdPath vaultView}.mount";
  gatewayConfig = pkgs.writeText "hermes-config.yaml" (builtins.toJSON {
    model.default = "\${HERMES_MODEL}";
    terminal.cwd = workspace;
    allow_all_users = false;
    multiplex_profiles = false;
    unauthorized_dm_behavior = "ignore";
  });
in
{
  users.groups.${vaultGroup} = { };
  system.fsPackages = [ pkgs.bindfs ];

  systemd.mounts = [
    {
      description = "Obsidian vault for Hermes";
      what = obsidianSync.WorkingDirectory;
      where = vaultView;
      type = "fuse.bindfs";
      options = lib.concatStringsSep "," [
        "nofail"
        "rw"
        "nodev"
        "nosuid"
        "noexec"
        "nosymfollow"
        "force-user=root"
        "force-group=${vaultGroup}"
        "perms=0000:g+rwD"
        "create-for-user=${obsidianSync.User}"
        "create-for-group=${vaultOwner.group}"
        "create-with-perms=0000:u+rwD"
        "chmod-deny"
        "chown-deny"
        "chgrp-deny"
        "xattr-none"
      ];
      after = [ "systemd-tmpfiles-setup.service" ];
      unitConfig.ConditionFileNotEmpty = secretsFile;
      mountConfig.DirectoryMode = "0700";
    }
  ];

  systemd.services.hermes-agent = {
    description = "Hermes Agent Telegram gateway";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" vaultMount ];
    bindsTo = [ vaultMount ];
    path = [ hermes pkgs.bash pkgs.git ];

    unitConfig.ConditionFileNotEmpty = secretsFile;
    environment = {
      HOME = stateDir;
      HERMES_HOME = "${stateDir}/.hermes";
      HERMES_MANAGED = "nixos";
      HERMES_MANAGED_DIR = "%d";
    };
    serviceConfig = {
      ExecStart = "${lib.getExe hermes} gateway run";
      DynamicUser = true;
      SupplementaryGroups = [ vaultGroup ];
      StateDirectory = [ "hermes" "hermes-workspace" ];
      StateDirectoryMode = "0700";
      WorkingDirectory = workspace;
      LoadCredential = [
        "config.yaml:${gatewayConfig}"
        ".env:${secretsFile}"
      ];
      UMask = "0077";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      ProtectProc = "invisible";
      ReadWritePaths = [ vaultView ];
      InaccessiblePaths = [ "${vaultView}/.obsidian" ];
      PrivateTmp = true;
      PrivateDevices = true;
      Restart = "on-failure";
      RestartSec = "10s";
    };
  };
}
