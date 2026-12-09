{ config, lib, pkgs, nixcfgPath, ... }:
let
  mihomoConfig = pkgs.callPackage ../../../../common/pkgs/mihomo-config { };
  vpnEditConfig = pkgs.callPackage ../../../../common/pkgs/vpn-edit-config.nix {
    mihomo-config = mihomoConfig;
  };
  vpnMenu = pkgs.writeShellApplication {
    name = "vpn-menu";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      export PATH="/opt/homebrew/bin:/run/current-system/sw/bin:${config.home.profileDirectory}/bin:$PATH"

      pick() {
        local title=$1 section=$2 placeholder=$3
        vicinae dmenu --no-quick-look -n "$title" -s "$section" -p "$placeholder"
      }

      show_error() {
        printf '%s\n' "$1" | pick "VPN error" "Press Enter or Esc to return" "Error" >/dev/null || true
      }

      while :; do
        sub=$(vpn subscription 2>/dev/null || printf 'unavailable')
        srv=$(vpn status 2>/dev/null || printf 'unavailable')
        status="Subscription: $sub · Server: $srv"

        choice=$(printf '%s\n' \
          "Switch subscription" \
          "Choose server" \
          "Refresh servers" \
          "Edit config" \
          | pick "VPN" "$status" "Search VPN actions…") || exit 0

        case "$choice" in
          "Switch subscription")
            if ! raw=$(vpn subscriptions 2>&1); then
              show_error "$raw"
              continue
            fi
            keys=()
            labels=()
            while IFS=$'\t' read -r key label; do
              [ -n "$key" ] && [ -n "$label" ] || continue
              keys+=("$key")
              labels+=("$label")
            done <<< "$raw"
            if [ "''${#labels[@]}" -eq 0 ]; then
              show_error "No subscriptions available"
              continue
            fi
            picked=$(printf '%s\n' "''${labels[@]}" | pick "VPN subscriptions" "$status" "Choose subscription…") || continue
            for i in "''${!labels[@]}"; do
              if [ "''${labels[$i]}" = "$picked" ]; then
                if ! err=$(vpn subscription "''${keys[$i]}" 2>&1); then
                  show_error "$err"
                fi
                break
              fi
            done
            ;;
          "Choose server")
            if ! raw=$(vpn nodes 2>&1); then
              show_error "$raw"
              continue
            fi
            names=()
            labels=()
            while IFS=$'\t' read -r delay name; do
              [ -n "$delay" ] && [ -n "$name" ] || continue
              names+=("$name")
              if [ "$delay" = "0" ]; then
                labels+=("$name · --")
              else
                labels+=("$name · ''${delay} ms")
              fi
            done <<< "$raw"
            if [ "''${#labels[@]}" -eq 0 ]; then
              show_error "No servers available"
              continue
            fi
            picked=$(printf '%s\n' "''${labels[@]}" | pick "VPN servers" "$status" "Choose server…") || continue
            for i in "''${!labels[@]}"; do
              if [ "''${labels[$i]}" = "$picked" ]; then
                if ! err=$(vpn select "''${names[$i]}" 2>&1); then
                  show_error "$err"
                fi
                break
              fi
            done
            ;;
          "Refresh servers")
            if ! err=$(vpn refresh 2>&1); then
              show_error "$err"
            fi
            ;;
          "Edit config")
            /usr/bin/open -na "${config.home.homeDirectory}/Applications/Home Manager Apps/Ghostty.app" \
              --args -e ${lib.getExe vpnEditConfig} "${nixcfgPath}/common/dotfiles/mihomo.yaml"
            exit 0
            ;;
          *)
            exit 0
            ;;
        esac
      done
    '';
  };
  vicinaeScript = pkgs.writeText "vicinae-vpn-script" ''
    #!/bin/sh
    # @vicinae.schemaVersion 1
    # @vicinae.title VPN
    # @vicinae.mode silent
    # @vicinae.exec ["/bin/sh"]
    exec ${lib.getExe vpnMenu}
  '';
  scriptsDir = "${config.xdg.dataHome}/vicinae/scripts";
in
{
  home.packages = [
    vpnMenu
    vpnEditConfig
  ];

  home.activation.vicinaeVpnScript = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    dir=${lib.escapeShellArg scriptsDir}
    run ${pkgs.coreutils}/bin/install -d -m 0755 "$dir"
    if [ -z "''${DRY_RUN:-}" ]; then
      tmp=$(${pkgs.coreutils}/bin/mktemp "$dir/.vpn.XXXXXX")
      trap '${pkgs.coreutils}/bin/rm -f "$tmp"' EXIT
      ${pkgs.coreutils}/bin/install -m 0755 ${vicinaeScript} "$tmp"
      ${pkgs.coreutils}/bin/mv -f "$tmp" "$dir/vpn"
      trap - EXIT
    fi
  '';
}
