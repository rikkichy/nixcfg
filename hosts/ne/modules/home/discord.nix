{ pkgs, lib, ... }:

let
  discord = pkgs.discord.overrideAttrs (old: {
    postInstall = (old.postInstall or "") + ''
      substituteInPlace "$out/Applications/Discord.app/Contents/Resources/build_info.json" \
        --replace-fail '"version":' '"disableUpdater": true, "version":'
    '';
  });
  disableUpdates = discord.disableBreakingUpdates.overrideAttrs {
    skipModuleUpdate = "true";
  };
in
{
  home.packages = [ discord ];

  home.activation.discord = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${lib.getExe disableUpdates}
    run ${discord.stageModules} "${discord}/share/discord/modules"
  '';
}
