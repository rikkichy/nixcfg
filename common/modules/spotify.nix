{ config, pkgs, lib, inputs, ... }:

let
  spotifyPalette = "${config.xdg.configHome}/spicetify/colors.css";
  resources = if pkgs.stdenv.hostPlatform.isDarwin then
    "Applications/Spotify.app/Contents/Resources"
  else
    "share/spotify";
in
{
  imports = [ inputs.spicetify-nix.homeManagerModules.spicetify ];

  _module.args.spotifyPalette = spotifyPalette;
  _module.args.spotifyPaletteTemplate = {
    input_path = ../dotfiles/matugen/templates/spotify-palette.css;
    output_path = spotifyPalette;
  };

  programs.spicetify = {
    enable = true;
    theme = {
      name = "Wallpaper";
      src = pkgs.writeTextDir "color.ini" "[Wallpaper]\n";
      replaceColors = true;
      injectCss = false;
      injectThemeJs = false;
      homeConfig = false;
      overwriteAssets = false;
    };
    colorScheme = "Wallpaper";
    updateXpui = xpui: lib.recursiveUpdate xpui { Preprocesses.remove_rtl_rule = false; };
    spotifyPackage = pkgs.spotify.overrideAttrs (old: {
      postFixup = (old.postFixup or "") + ''
        index="$out/${resources}/Apps/xpui/index.html"
        test "$(grep -oF 'src="/xpui-modules.js"' "$index" | wc -l)" -eq 1
        test "$(grep -oF 'Spicetify.Config=' "$index" | wc -l)" -eq 1
        mkdir -p "$out/share/spicetify"
        cp "$out/${resources}/Apps/xpui/colors.css" "$out/share/spicetify/colors.css"
      '' + lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
        rm "$out/${resources}/Apps/xpui/colors.css"
        ln -s ${lib.escapeShellArg spotifyPalette} "$out/${resources}/Apps/xpui/colors.css"
      '';
    });
  };

  home.activation.spotifyPalette = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    palette=${lib.escapeShellArg spotifyPalette}
    if [ ! -e "$palette" ]; then
      run mkdir -p "$(dirname "$palette")"
      run cp ${config.programs.spicetify.spicedSpotify}/share/spicetify/colors.css "$palette"
      run chmod u+w "$palette"
    fi
  '';
}
