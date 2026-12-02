{ pkgs, ... }:

{
  imports = [
    ../../common/modules/nh.nix
    ./hardware.nix
    ./storage.nix
    ./modules/system/impermanence.nix
    ./modules/system/nix.nix
    ./boot.nix
    ./hardware-policy.nix
    ./lighting.nix
    ./modules/system/security.nix
    ./modules/system/session.nix
    ./modules/system/audio.nix
    ./modules/system/gaming.nix
    ./modules/system/flatpak.nix
    ./modules/system/networking.nix
    ./modules/system/applications.nix
    ./modules/system/anticheat.nix
    ./modules/system/locale.nix
  ];

  networking.hostName = "nix";

  nixpkgs.config.allowUnfree = true;

  programs.fish.enable = true;

  users.users.ri = {
    isNormalUser = true;
    shell = pkgs.fish;

    extraGroups = [ "wheel" "networkmanager" "gamemode" "docker" "video" ];
  };

  system.stateVersion = "26.05";
}
