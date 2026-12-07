{ pkgs, lib, ... }:

{
  imports = [
    ../../common/modules/nh.nix
    ./modules/system/nix.nix
    ./modules/system/homebrew.nix
    ./modules/system/preferences.nix
  ];

  nixpkgs.hostPlatform = "aarch64-darwin";
  nixpkgs.config.allowUnfreePredicate =
    pkg:
    builtins.elem (lib.getName pkg) [
      "antigravity-cli"
      "discord"
      "google-chrome"
      "obsidian"
      "spotify"
    ];

  environment.variables.HOMEBREW_NO_ANALYTICS = "1";

  programs.fish.enable = true;
  security.pam.services.sudo_local = {
    touchIdAuth = true;
    reattach = true;
  };

  networking.hostName = "ne";
  system.primaryUser = "rii";
  users.users.rii.home = "/Users/rii";
  users.users.rii.shell = pkgs.fish;

  system.stateVersion = 6;
}
