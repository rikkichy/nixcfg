{ inputs }:

final: prev: {
  vpn = final.callPackage ../../../common/pkgs/vpn.nix { };

  tg-ws-proxy = final.callPackage ../../../common/pkgs/tg-ws-proxy.nix {
    src = inputs.tg-ws-proxy;
  };

  waydroid-pinch = final.callPackage ./waydroid-pinch { };
  strata = final.callPackage ./strata.nix { };
  openbot = final.callPackage ./openbot.nix { };

  google-sans-rounded =
    final.callPackage ./ricing/google-sans-rounded.nix { };
  mignon-icon-theme =
    final.callPackage ./ricing/mignon-icon-theme.nix { };
}
