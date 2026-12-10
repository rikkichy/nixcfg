{ config, lib, pkgs, ... }:
let
  renderer = pkgs.callPackage ../pkgs/mihomo-config { };
  template = pkgs.callPackage ../pkgs/mihomo-template.nix {
    mihomo-config = renderer;
  };
  reloadScript = pkgs.writeShellScript "mihomo-reload-check" ''
    set -eu
    dir="$RUNTIME_DIRECTORY"
    mkdir -p "$dir/providers"
    printf 'proxies: []\n' > "$dir/providers/primary.yaml"
    printf 'proxies: []\n' > "$dir/providers/quattro.yaml"
    ${lib.getExe renderer} --dry-run \
      ${lib.escapeShellArg config.networking.hostName} \
      ${template} \
      /etc/mihomo/subscription.url \
      /etc/mihomo/quattro.url \
      "$dir/config.yaml"
    HOME="$dir" ${lib.getExe pkgs.mihomo} -t -d "$dir" -f "$dir/config.yaml"
    exec ${pkgs.systemd}/bin/systemctl try-restart mihomo.service
  '';
  refreshScript = pkgs.writeShellScript "mihomo-refresh" ''
    set -eu
    api=http://127.0.0.1:9090
    hdr=/run/mihomo-api.header
    ${lib.getExe pkgs.curl} -fsS --noproxy '*' --header "@$hdr" --max-time 5 -X DELETE "$api/connections"
    failed=0
    for provider in primary quattro; do
      ${lib.getExe pkgs.curl} -fsS --noproxy '*' --header "@$hdr" --max-time 15 -X PUT "$api/providers/proxies/$provider" || failed=1
      ${lib.getExe pkgs.curl} -fsS --noproxy '*' --header "@$hdr" --max-time 15 "$api/providers/proxies/$provider/healthcheck" || failed=1
    done
    exit "$failed"
  '';
  nmDispatch = pkgs.writeShellScript "mihomo-nm-dispatch" ''
    set -eu
    iface="''${1:-}"
    action="''${2:-}"
    case "$action" in
      up) ;;
      *) exit 0 ;;
    esac
    case "$iface" in
      ""|mihomo|lo|docker*|br-*|veth*|waydroid*|virbr*|tun*|tap*|tailscale*) exit 0 ;;
    esac
    if [ -r /run/mihomo-api.header ] && ${pkgs.systemd}/bin/systemctl is-active --quiet mihomo.service; then
      ${pkgs.systemd}/bin/systemctl start --no-block mihomo-refresh.service
    fi
  '';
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

  networking.networkmanager = {
    unmanaged = [ "interface-name:mihomo" ] ++ lib.optional config.services.tailscale.enable "interface-name:${config.services.tailscale.interfaceName}";
    dispatcherScripts = [
      {
        source = nmDispatch;
        type = "basic";
      }
    ];
  };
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
      ExecStart = "${lib.getExe renderer} ${lib.escapeShellArg config.networking.hostName} ${template} /etc/mihomo/subscription.url /etc/mihomo/quattro.url /run/mihomo/config.yaml /run/mihomo-api.header ${lib.escapeShellArg config.users.users.ri.name}";
    };
  };
  systemd.services.mihomo = {
    restartTriggers = [ template renderer ];
    serviceConfig = {
      Restart = "on-failure";
      RestartSec = "5s";
    };
  };
  systemd.services.mihomo-refresh = {
    description = "Flush stale Mihomo connections and refresh providers";
    after = [ "mihomo.service" ];
    partOf = [ "mihomo.service" ];
    unitConfig.ConditionPathExists = "/run/mihomo-api.header";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = refreshScript;
    };
  };
  systemd.services.mihomo-reload = {
    description = "Validate Mihomo subscription inputs and restart Mihomo";
    unitConfig.ConditionPathExists = [
      "/etc/mihomo/subscription.url"
      "/etc/mihomo/quattro.url"
    ];
    serviceConfig = {
      Type = "oneshot";
      UMask = "0077";
      RuntimeDirectory = "mihomo-check";
      RuntimeDirectoryMode = "0700";
      ExecStart = reloadScript;
    };
  };
  systemd.paths.mihomo-reload = {
    description = "Watch Mihomo subscription files for updates";
    wantedBy = [ "multi-user.target" ];
    pathConfig = {
      PathChanged = [
        "/etc/mihomo/subscription.url"
        "/etc/mihomo/quattro.url"
      ];
      Unit = "mihomo-reload.service";
    };
  };
}
