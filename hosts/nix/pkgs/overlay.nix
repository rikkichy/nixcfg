{ inputs }:

final: prev: {
  tg-ws-proxy = final.callPackage ../../../common/pkgs/tg-ws-proxy.nix {
    src = inputs.tg-ws-proxy;
  };

  waydroid-pinch = final.callPackage ./waydroid-pinch { };
  strata = final.callPackage ./strata.nix { };
  openbot = final.callPackage ./openbot.nix { };
  discord-phoenix = final.callPackage ./discord-phoenix.nix { };
  nokochat = final.callPackage ./nokochat.nix { };

  google-sans-rounded = final.callPackage ./ricing/google-sans-rounded.nix {
    src = inputs.google-sans-rounded;
  };
  mignon-icon-theme = final.callPackage ./ricing/mignon-icon-theme.nix {
    src = inputs.mignon-icon-theme;
  };
}
