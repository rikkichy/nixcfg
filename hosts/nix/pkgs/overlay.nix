{ inputs }:

final: prev: {
  vpn = final.callPackage ../../../common/pkgs/vpn.nix { };

  tg-ws-proxy = final.callPackage ../../../common/pkgs/tg-ws-proxy.nix {
    src = inputs.tg-ws-proxy;
  };

  waydroid-pinch = final.callPackage ./waydroid-pinch { };
  strata = final.callPackage ./strata.nix { };
  openbot = final.callPackage ./openbot.nix { };
  cachyos-eac = final.callPackage ./cachyos-eac.nix { };

  epic-games-launcher = prev.epic-games-launcher.override {
    fetchurl = _: final.fetchurl {
      url = "https://content-download-egs.distro.on.epicgames.com/Builds/EGLv2/0.125.0%2Bg9b596b0/Linux/EpicGamesLauncher-x86_64.deb";
      hash = "sha256-FLFVUdAzcdcLOpDeHrU7fYoURwA9rGqTv/V7EaJ4THI=";
    };
  };

  google-sans-rounded =
    final.callPackage ./ricing/google-sans-rounded.nix { };
  mignon-icon-theme =
    final.callPackage ./ricing/mignon-icon-theme.nix { };
}
