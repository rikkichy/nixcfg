{ config, pkgs, lib, spotifyPalette, ... }:

let
  updateDirectory = "${config.home.homeDirectory}/Library/Application Support/Spotify/PersistentCache/Update";
  app = "${config.home.homeDirectory}/${config.targets.darwin.copyApps.directory}/Spotify.app";
  blockUpdates = pkgs.writeShellApplication {
    name = "spotify-block-updates";
    runtimeInputs = [ pkgs.coreutils ];
    text = builtins.readFile ../../dotfiles/spotify/block-updates.sh;
  };
in
{
  home.activation.spotifyUpdates = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${lib.getExe blockUpdates} ${lib.escapeShellArg updateDirectory}
  '';

  home.activation.spotifyColors = lib.hm.dag.entryAfter [ "copyApps" "spotifyPalette" ] ''
    run ln -sfn ${lib.escapeShellArg spotifyPalette} ${lib.escapeShellArg "${app}/Contents/Resources/Apps/xpui/colors.css"}
  '';
}
