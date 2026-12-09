{ config, lib, pkgs, ... }:
let
  renderer = pkgs.callPackage ../../../../common/pkgs/mihomo-config { };
  template = pkgs.callPackage ../../../../common/pkgs/mihomo-template.nix {
    mihomo-config = renderer;
  };
  startScript = pkgs.writeShellScript "mihomo-start" ''
    set -eu
    umask 077
    ${pkgs.coreutils}/bin/install -d -m 0700 /var/run/mihomo /var/db/mihomo
    ${lib.getExe renderer} \
      ${lib.escapeShellArg config.networking.hostName} \
      ${template} \
      /etc/mihomo/subscription.url \
      /etc/mihomo/quattro.url \
      /var/run/mihomo/config.yaml \
      /var/run/mihomo-api.header \
      ${lib.escapeShellArg config.system.primaryUser}
    exec ${lib.getExe pkgs.mihomo} -d /var/db/mihomo -f /var/run/mihomo/config.yaml
  '';
  reloadScript = pkgs.writeShellScript "mihomo-reload-check" ''
    set -eu
    umask 077
    [ -f /etc/mihomo/subscription.url ] && [ -f /etc/mihomo/quattro.url ] || exit 0
    dir=$(${pkgs.coreutils}/bin/mktemp -d /var/run/mihomo-check.XXXXXX)
    trap '${pkgs.coreutils}/bin/rm -rf -- "$dir"' EXIT
    ${pkgs.coreutils}/bin/mkdir -p "$dir/providers"
    printf 'proxies: []\n' > "$dir/providers/primary.yaml"
    printf 'proxies: []\n' > "$dir/providers/quattro.yaml"
    ${lib.getExe renderer} --dry-run \
      ${lib.escapeShellArg config.networking.hostName} \
      ${template} \
      /etc/mihomo/subscription.url \
      /etc/mihomo/quattro.url \
      "$dir/config.yaml"
    HOME="$dir" ${lib.getExe pkgs.mihomo} -t -d "$dir" -f "$dir/config.yaml"
    exec /bin/launchctl kickstart -k system/org.nixos.mihomo
  '';
  refreshScript = pkgs.writeShellScript "mihomo-refresh" ''
    set -eu
    api=http://127.0.0.1:9090
    hdr=/var/run/mihomo-api.header
    [ -r "$hdr" ] || exit 0
    /bin/launchctl print system/org.nixos.mihomo 2>/dev/null \
      | ${pkgs.gnugrep}/bin/grep -Eq '^[[:space:]]*state = running$' || exit 0
    ${lib.getExe pkgs.curl} -fsS --noproxy '*' --header "@$hdr" --max-time 5 -X DELETE "$api/connections"
    failed=0
    for provider in primary quattro; do
      ${lib.getExe pkgs.curl} -fsS --noproxy '*' --header "@$hdr" --max-time 15 -X PUT "$api/providers/proxies/$provider" || failed=1
      ${lib.getExe pkgs.curl} -fsS --noproxy '*' --header "@$hdr" --max-time 15 "$api/providers/proxies/$provider/healthcheck" || failed=1
    done
    exit "$failed"
  '';
in
{
  environment.systemPackages = [ (pkgs.callPackage ../../../../common/pkgs/vpn.nix { }) ];

  launchd.daemons.mihomo.serviceConfig = {
    ProgramArguments = [ "${startScript}" ];
    RunAtLoad = true;
    KeepAlive.PathState."/etc/mihomo/subscription.url" = true;
    ThrottleInterval = 5;
    StandardOutPath = "/var/log/mihomo.log";
    StandardErrorPath = "/var/log/mihomo.log";
  };

  launchd.daemons.mihomo-reload.serviceConfig = {
    ProgramArguments = [ "${reloadScript}" ];
    WatchPaths = [
      "/etc/mihomo/subscription.url"
      "/etc/mihomo/quattro.url"
    ];
    ThrottleInterval = 5;
    StandardOutPath = "/var/log/mihomo-reload.log";
    StandardErrorPath = "/var/log/mihomo-reload.log";
  };

  launchd.daemons.mihomo-refresh.serviceConfig = {
    ProgramArguments = [ "${refreshScript}" ];
    WatchPaths = [ "/var/run/resolv.conf" ];
    ThrottleInterval = 5;
    StandardOutPath = "/var/log/mihomo-refresh.log";
    StandardErrorPath = "/var/log/mihomo-refresh.log";
  };
}
