{ pkgs, nixcfgPath, ... }:

{
  xdg.desktopEntries = let
    toolEntry = name: exec: icon: {
      inherit name exec icon;
      terminal = false;
      categories = [ "System" ];
      settings.OnlyShowIn = "X-DesktopTools;";
    };
    terminalEntry = name: command: toolEntry name
      "${pkgs.foot}/bin/foot --app-id=nix-menu --title=Nix --hold ${command}";
  in {
    hyprpicker = toolEntry "Color picker" "${pkgs.hyprpicker}/bin/hyprpicker -a" "applications-graphics"
      // { categories = [ "Utility" ]; };
    bemoji = toolEntry "Emoji" "quickshell -c expressive ipc call desktop toggle emoji" "accessories-character-map";
    sunp = toolEntry "Blue-light filter" "quickshell -c expressive ipc call desktop toggle night-light" "indicator-weather";
    vpnp = toolEntry "VPN" "quickshell -c expressive ipc call desktop toggle vpn" "network-vpn";
    reboot = toolEntry "Reboot" "${pkgs.systemd}/bin/systemctl reboot" "system-reboot";
    shutdown = toolEntry "Shutdown" "${pkgs.systemd}/bin/systemctl poweroff" "system-shutdown";
    wpp = toolEntry "Wallpaper" "wpp" "accessories-image-viewer";
    awpp = toolEntry "Animated wallpaper" "awpp" "totem";
    nix-switch = terminalEntry "Switch"
      ''nh os switch --no-rom "${nixcfgPath}" --hostname nix --no-update-lock-file''
      "system-software-update";
    nix-update = terminalEntry "Update"
      ''nh os boot --no-rom "${nixcfgPath}" --hostname nix --update''
      "system-software-install";
    nix-clean = terminalEntry "Clean"
      "nh clean all --keep 5 --keep-since 14d --ask"
      "user-trash";
    waydroid-nvidia-setup = terminalEntry "Waydroid NVIDIA setup"
      "sudo waydroid-nvidia-setup"
      "preferences-system";
  };
}
