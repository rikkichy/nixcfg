{ inputs }:

final: prev: {
  tg-ws-proxy = final.callPackage ../../../common/pkgs/tg-ws-proxy.nix {
    src = inputs.tg-ws-proxy;
  };

  waydroid-pinch = final.callPackage ./waydroid-pinch { };
  strata = final.callPackage ./strata.nix { };
  openbot = final.callPackage ./openbot.nix { };
  discord-phoenix = final.callPackage ./discord-phoenix.nix { };

  discord = prev.discord.override {
    unwrappedDiscord = prev.discord.unwrappedDiscord.overrideAttrs (old: {
      postInstall = old.postInstall + ''
        info="$out/opt/Discord/resources/build_info.json"
        ${final.lib.getExe final.jq} --arg modules "$out/opt/Discord/modules" \
          '. + {disableUpdater: true, localModulesRoot: $modules}' "$info" > "$info.new"
        mv "$info.new" "$info"
      '';
    });
  };

  google-sans-rounded = final.callPackage ./ricing/google-sans-rounded.nix {
    src = inputs.google-sans-rounded;
  };
  mignon-icon-theme = final.callPackage ./ricing/mignon-icon-theme.nix {
    src = inputs.mignon-icon-theme;
  };
}
