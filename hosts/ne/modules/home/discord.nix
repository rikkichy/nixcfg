{ pkgs, ... }:

let
  discord = pkgs.discord.overrideAttrs (old: {
    postInstall = (old.postInstall or "") + ''
      resources="$out/Applications/Discord.app/Contents/Resources"
      substituteInPlace "$resources/build_info.json" \
        --replace-fail '"version":' '"disableUpdater": true, "standaloneModules": true, "version":'
      mv "$out/share/discord/modules" "$resources/standalone_modules"
      ln -sf ../Applications/Discord.app/Contents/MacOS/Discord "$out/bin/Discord"
    '';
  });
in
{
  home.packages = [ discord ];
}
