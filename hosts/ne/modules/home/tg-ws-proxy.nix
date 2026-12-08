{ config, inputs, lib, pkgs, ... }:

let
  tg-ws-proxy = pkgs.callPackage ../../../../common/pkgs/tg-ws-proxy.nix {
    src = inputs.tg-ws-proxy;
  };
  stateDir = "${config.xdg.stateHome}/tg-ws-proxy";
  startProxy = pkgs.writeShellScript "tg-ws-proxy-start" ''
    set -eu
    umask 077
    dir=${lib.escapeShellArg stateDir}
    ${pkgs.coreutils}/bin/mkdir -p -m 0700 "$dir"
    if [ ! -e "$dir/secret" ] && [ ! -L "$dir/secret" ]; then
      tmp="$dir/.secret.$$"
      trap '${pkgs.coreutils}/bin/rm -f "$tmp"' EXIT
      ${pkgs.openssl}/bin/openssl rand -hex 16 > "$tmp"
      ${pkgs.coreutils}/bin/mv "$tmp" "$dir/secret"
      trap - EXIT
    fi
    [ -s "$dir/secret" ]
    exec ${lib.getExe tg-ws-proxy} \
      --host 127.0.0.1 --port 1443 --secret "$(${pkgs.coreutils}/bin/cat "$dir/secret")"
  '';
in
{
  launchd.agents.tg-ws-proxy = {
    enable = true;
    config = {
      ProgramArguments = [ "${startProxy}" ];
      RunAtLoad = true;
      KeepAlive = true;
      ProcessType = "Background";
      ThrottleInterval = 30;
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/tg-ws-proxy.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/tg-ws-proxy.log";
    };
  };
}
