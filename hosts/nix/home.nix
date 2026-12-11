{ pkgs, ... }:

{
  imports = [
    ./modules/home/quickshell.nix
    ./modules/home/desktop-tools.nix
    ./modules/home/matugen.nix
    ./modules/home/applications.nix
    ../../common/modules/chrome-profile.nix
    ../../common/modules/spotify.nix
    ../../common/modules/shell.nix
    ../../common/modules/ssh.nix
    ../../common/modules/neovim.nix
    ./modules/home/foot.nix
  ];

  home.stateVersion = "26.05";

  home.pointerCursor = {
    enable = true;
    package = pkgs.bibata-cursors;
    name = "Bibata-Modern-Ice";
    size = 24;
    gtk.enable = true;
    x11.enable = true;
  };

  home.packages = with pkgs; [
    antigravity-cli
    libnotify

    hyprshot
  ];
}
