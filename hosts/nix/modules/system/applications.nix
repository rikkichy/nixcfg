{ config, inputs, lib, pkgs, ... }:

let
  chrome = import ../../../../common/lib/chrome-policies.nix { inherit pkgs; };
  waydroidNvidia = inputs.waydroid-nvidia;
  waydroid = pkgs.callPackage ../../pkgs/waydroid.nix {
    waydroidNvidia = waydroidNvidia.packages.${pkgs.stdenv.hostPlatform.system};
  };
in

{
  programs.git.enable = true;

  environment.systemPackages = with pkgs; [
    google-chrome

    inputs.self.packages.${stdenv.hostPlatform.system}.filen


    yubioath-flutter
    age-plugin-yubikey
    yubikey-manager
    pam_u2f


    lm_sensors

    file-roller
    catfish

    swayimg
    mpv
    audacity
    qbittorrent
    obsidian
    bitwarden-desktop
    onlyoffice-desktopeditors
    strata
    openbot

    discord
    telegram-desktop

    pavucontrol

    android-tools
    waydroid-pinch

    wl-clipboard nvtop yt-dlp

    glib

    hyprpicker
    adwaita-icon-theme
    qtengine

    playerctl
    xdg-user-dirs

    tg-ws-proxy
    trash-cli
  ];

  programs.localsend = {
    enable = true;
    openFirewall = false;
    package = pkgs.localsend.overrideAttrs {
      runtimeDependencies = [ ];
      extraWrapProgramArgs = [
        "--prefix"
        "LD_LIBRARY_PATH"
        ":"
        "${lib.makeLibraryPath [ pkgs.zlib ]}:${builtins.placeholder "out"}/app/localsend/lib"
      ];
    };
  };

  programs.obs-studio = {
    enable = true;
    package = pkgs.obs-studio.override { cudaSupport = true; };
  };

  services.gvfs.enable = true;

  programs.thunar = {
    enable = true;
    plugins = with pkgs; [
      thunar-volman
      thunar-archive-plugin
      thunar-vcs-plugin
    ];
  };

  services.tumbler.enable = true;

  programs.chromium = {
    enable = true;
    defaultSearchProviderEnabled = true;
    defaultSearchProviderSearchURL = chrome.searchUrl;
    extraOpts = chrome.policies // {
      "3rdparty".extensions.${chrome.ubolId} = chrome.ubolPolicy;
    };
  };

  virtualisation.docker = {
    enable = true;
    enableOnBoot = false;
    autoPrune.enable = true;
  };

  virtualisation.waydroid = {
    enable = true;
    package = waydroid;
  };

  systemd.services.waydroid-container = {
    wants = [ "sys-subsystem-waydroid_nvidia-render.device" ];
    after = [ "sys-subsystem-waydroid_nvidia-render.device" ];
    path = waydroid.runtimePath ++ [ config.system.path ];
    preStart = "${waydroid}/lib/waydroid-nvidia/native/dev/driver-mode verify-active";
  };
  services.udev.packages = [
    (pkgs.writeTextDir "lib/udev/rules.d/70-waydroid-nvidia-gpu.rules" (
      builtins.readFile "${waydroidNvidia.inputs.wnv-src}/packaging/aur/waydroid-nvidia-bin/waydroid-nvidia-gpu.rules"
    ))
  ];

}
