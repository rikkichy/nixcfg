{ config, pkgs, lib, nixcfgPath, ... }:

let
  quickshellRoot = ../../dotfiles/ricing/quickshell;
  quickshellSource = lib.fileset.toSource {
    root = quickshellRoot;
    fileset = lib.fileset.fileFilter (
      file:
      file.hasExt "qml"
      || file.hasExt "js"
      || file.hasExt "svg"
      || file.name == "qmldir"
      || file.name == "NOTICE"
      || lib.hasPrefix "LICENSE." file.name
    ) quickshellRoot;
  };

  mihomoConfig = pkgs.callPackage ../../../../common/pkgs/mihomo-config { };

  vpnEditConfig = pkgs.writeShellApplication {
    name = "vpn-edit-config";
    runtimeInputs = [ pkgs.neovim pkgs.mihomo mihomoConfig pkgs.coreutils ];
    text = ''
      path="''${1:-}"
      if [ -z "$path" ] || [ ! -f "$path" ]; then
        echo "Missing Mihomo template path." >&2
        read -r -p "Press Enter to close..." _ || true
        exit 1
      fi
      before=$(sha256sum "$path" | cut -d' ' -f1)
      tmp=$(mktemp -d)
      trap 'rm -rf -- "$tmp"' EXIT
      mkdir -p "$tmp/providers"
      printf 'proxies: []\n' > "$tmp/providers/primary.yaml"
      printf 'proxies: []\n' > "$tmp/providers/quattro.yaml"
      while :; do
        nvim "$path"
        after=$(sha256sum "$path" | cut -d' ' -f1)
        if [ "$after" = "$before" ]; then
          exit 0
        fi
        if mihomo-config --check "$path" "$tmp/config.yaml" && HOME="$tmp" mihomo -t -d "$tmp" -f "$tmp/config.yaml"; then
          printf '\nMihomo template valid. Deploy with: ns (or nh os switch --no-rom)\n'
          read -r -p "Press Enter to close..." _ || true
          exit 0
        fi
        printf '\nMihomo template validation failed.\n'
        read -r -p "Re-open in nvim? [Y/n]: " answer || answer=n
        case "''${answer:-y}" in
          y|Y|yes|YES) ;;
          *) exit 0 ;;
        esac
      done
    '';
  };

  desktopApps = pkgs.writeShellApplication {
    name = "expressive-apps";
    runtimeInputs = [
      (pkgs.python3.withPackages (python: [ python.pygobject3 ]))
      pkgs.xdg-terminal-exec
      pkgs.foot
    ];
    text = ''
      exec python3 ${../../dotfiles/ricing/quickshell/desktop-apps.py} "$@"
    '';
  };
in
{
  home.packages = with pkgs; [ quickshell blueman ];

  systemd.user.services.quickshell = {
    Unit = {
      Description = "Material 3 Expressive desktop shell";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      X-Restart-Triggers = [ "${quickshellSource}" ];
    };
    Service = {
      ExecStart = "${pkgs.quickshell}/bin/quickshell --no-duplicate --config expressive";
      Restart = "on-failure";
      RestartSec = "2s";
      Slice = "session.slice";
      Environment = [
        "PATH=${lib.makeBinPath [ desktopApps vpnEditConfig pkgs.networkmanager pkgs.foot pkgs.pavucontrol pkgs.blueman pkgs.hyprland pkgs.systemd pkgs.neovim pkgs.wl-clipboard pkgs.libnotify ]}:/etc/profiles/per-user/ri/bin:/run/current-system/sw/bin"
        "QT_QUICK_CONTROLS_STYLE=Basic"
        "QT_SCALE_FACTOR=1.2"
        "QS_EMOJI_DATA=${pkgs.unicode-emoji.emoji-test}/share/unicode/emoji/emoji-test.txt"
        "QS_VPN_CONFIG=${nixcfgPath}/common/dotfiles/mihomo.yaml"
      ];
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  xdg.configFile = {
    "xdg-terminals.list".text = "foot.desktop\n";
    "autostart/blueman.desktop".text = ''
      [Desktop Entry]
      Type=Application
      Name=Blueman
      Hidden=true
    '';
    "quickshell/expressive".source = quickshellSource;
    "hypr".source = config.lib.file.mkOutOfStoreSymlink "${nixcfgPath}/hosts/nix/dotfiles/ricing/hypr";
  };
}
