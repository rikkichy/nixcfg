{ config, lib, pkgs, ... }:
let
  renderer = pkgs.callPackage ../pkgs/mihomo-config { };
in
{
  imports = [ ./nixos-mihomo-killswitch.nix ];

  environment.systemPackages = [ (pkgs.callPackage ../pkgs/vpn.nix { }) ];

  nix.settings.stalled-download-timeout = lib.mkDefault 20;

  services.mihomo = {
    enable = true;
    tunMode = true;
    processesInfo = false;
    configFile = "/run/mihomo/config.yaml";
  };

  networking.networkmanager.unmanaged = [ "interface-name:mihomo" ];
  networking.firewall.trustedInterfaces = [ "mihomo" ];
  networking.firewall.checkReversePath = "loose";

  systemd.services.mihomo-config = {
    description = "Render Mihomo's private configuration";
    before = [ "mihomo.service" ];
    requiredBy = [ "mihomo.service" ];
    serviceConfig = {
      Type = "oneshot";
      UMask = "0077";
      RuntimeDirectory = "mihomo";
      RuntimeDirectoryMode = "0700";
      RuntimeDirectoryPreserve = "yes";
      ExecStart = "${lib.getExe renderer} ${lib.escapeShellArg config.networking.hostName} ${../dotfiles/mihomo.yaml} /etc/mihomo/subscription.url /etc/mihomo/quattro.url /run/mihomo/config.yaml /run/mihomo-api.header ${lib.escapeShellArg config.users.users.ri.name}";
    };
  };
  systemd.services.mihomo = {
    restartTriggers = [ ../dotfiles/mihomo.yaml renderer ];
    serviceConfig = {
      Restart = "on-failure";
      RestartSec = "5s";
    };
  };
}
