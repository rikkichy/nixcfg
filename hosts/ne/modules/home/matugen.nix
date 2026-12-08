{ config, lib, pkgs, spotifyPaletteTemplate, lazyvimPaletteTemplate, ... }:

let
  ghosttyTheme = "${config.xdg.configHome}/ghostty/themes/Matugen";
  martaTheme = "${config.home.homeDirectory}/Library/Application Support/org.yanex.marta/Themes/Matugen.theme";
  wallpaperStore = "${config.home.homeDirectory}/Library/Application Support/com.apple.wallpaper/Store";
  stateDir = "${config.xdg.stateHome}/wallpaper-theme";
  defaultWallpaper = ../../../../hosts/nix/dotfiles/ricing/default-wallpaper.png;

  ghosttyTemplate = pkgs.writeText "ghostty-template" (
    builtins.replaceStrings
      (
        [
          "foreground="
          "background="
          "cursor="
          "selection="
        ]
        ++ builtins.genList (i: "color${toString i}=") 19
      )
      (
        [
          "foreground=#"
          "background=#"
          "cursor-color=#"
          "selection-background=#"
        ]
        ++ builtins.genList (i: "palette=${toString i}=#") 19
      )
      (builtins.readFile ../../../../common/dotfiles/matugen/templates/terminal-colors.conf)
  );

  matugenConfig = (pkgs.formats.toml { }).generate "matugen-config.toml" {
    config.source_color_index = 0;
    templates.ghostty = {
      input_path = ghosttyTemplate;
      output_path = ghosttyTheme;
      post_hook = "/usr/bin/pkill -USR2 -x ghostty 2>/dev/null || true";
    };
    templates.btop = {
      input_path = ../../../../common/dotfiles/matugen/templates/btop.theme;
      output_path = "${config.xdg.configHome}/btop/themes/wallpaper.theme";
      post_hook = "/usr/bin/pkill -USR2 -x btop 2>/dev/null || true";
    };
    templates.marta = {
      input_path = ../../dotfiles/marta/Matugen.theme;
      output_path = martaTheme;
    };
    templates.spotify = spotifyPaletteTemplate;
    templates.lazyvim = lazyvimPaletteTemplate;
  };

  readWallpaperPy = pkgs.writeText "read-macos-wallpaper.py" ''
    import os
    import plistlib
    import sys
    from pathlib import Path
    from urllib.parse import unquote, urlparse

    def decode_url(value):
        if not isinstance(value, str):
            return None
        path = unquote(urlparse(value).path) if value.startswith("file://") else value
        return path if path and os.path.isfile(path) else None

    def extract_choice(choice):
        if not isinstance(choice, dict):
            return None
        for entry in choice.get("Files") or []:
            if isinstance(entry, dict):
                found = decode_url(entry.get("relative"))
                if found:
                    return found
        raw = choice.get("Configuration")
        if isinstance(raw, bytes):
            try:
                cfg = plistlib.loads(raw)
            except Exception:
                return None
            return find_path(cfg)
        return None

    def find_path(obj):
        if isinstance(obj, dict):
            for key in ("url", "URL"):
                sub = obj.get(key)
                if isinstance(sub, dict):
                    found = decode_url(sub.get("relative"))
                    if found:
                        return found
                else:
                    found = decode_url(sub)
                    if found:
                        return found
            for key in ("Desktop", "Default", "AllSpacesAndDisplays", "SystemDefault", "Idle"):
                if key in obj:
                    found = find_path(obj[key])
                    if found:
                        return found
            choices = obj.get("Choices")
            if isinstance(choices, list):
                for choice in choices:
                    found = extract_choice(choice)
                    if found:
                        return found
            for key, val in obj.items():
                if key in ("Desktop", "Default", "AllSpacesAndDisplays", "SystemDefault", "Idle", "Choices", "url", "URL"):
                    continue
                found = find_path(val)
                if found:
                    return found
        elif isinstance(obj, list):
            for item in obj:
                found = find_path(item)
                if found:
                    return found
        return None

    plist_path = Path(sys.argv[1])
    if plist_path.is_file():
        with plist_path.open("rb") as f:
            data = plistlib.load(f)
        found = find_path(data)
        if found:
            print(found)
  '';

  wallpaperTheme = pkgs.writeShellApplication {
    name = "wallpaper-theme";
    runtimeInputs = [ pkgs.matugen pkgs.coreutils ];
    text = ''
      watch=0
      mode=""
      while [ "$#" -gt 0 ]; do
        case "$1" in
          --watch) watch=1 ;;
          dark|light) mode="$1" ;;
          *) printf 'usage: wallpaper-theme [--watch] [dark|light]\n' >&2; exit 2 ;;
        esac
        shift
      done

      if [ -z "$mode" ]; then
        if [ "$(/usr/bin/defaults read -g AppleInterfaceStyle 2>/dev/null || true)" = "Dark" ]; then
          mode=dark
        else
          mode=light
        fi
      fi

      wallpaper=$(/usr/bin/python3 ${readWallpaperPy} ${lib.escapeShellArg "${wallpaperStore}/Index.plist"} 2>/dev/null || true)
      if [ -z "$wallpaper" ] || [ ! -f "$wallpaper" ]; then
        wallpaper=$(/usr/bin/osascript -e 'tell application "System Events" to tell first desktop to get its picture' 2>/dev/null || true)
      fi
      if [ ! -f "$wallpaper" ]; then
        printf 'Wallpaper image not found: %s\n' "$wallpaper" >&2
        exit 1
      fi

      mtime=$(/usr/bin/stat -f '%m' "$wallpaper" 2>/dev/null || stat -c '%Y' "$wallpaper")
      stamp="$wallpaper:$mtime:$mode"
      stamp_file=${lib.escapeShellArg "${stateDir}/last"}
      if [ "$watch" -eq 1 ] && [ -r "$stamp_file" ] && [ "$(cat "$stamp_file")" = "$stamp" ]; then
        exit 0
      fi

      matugen image "$wallpaper" --type scheme-content --mode "$mode" --config ${matugenConfig}

      mkdir -p ${lib.escapeShellArg stateDir}
      tmp=$(mktemp ${lib.escapeShellArg "${stateDir}/.last.XXXXXX"})
      printf '%s\n' "$stamp" > "$tmp"
      mv -f "$tmp" "$stamp_file"
    '';
  };
in
{
  xdg.configFile."matugen/config.toml".source = matugenConfig;
  home.packages = [ wallpaperTheme ];

  home.activation.matugenSeed = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    ghostty_out=${lib.escapeShellArg ghosttyTheme}
    marta_out=${lib.escapeShellArg martaTheme}
    if [ ! -e "$ghostty_out" ] || [ ! -e "$marta_out" ]; then
      tmp=$(mktemp -d)
      trap 'rm -rf "$tmp"' EXIT
      cat > "$tmp/config.toml" <<EOF
[config]
source_color_index = 0

[templates.ghostty]
input_path = "${ghosttyTemplate}"
output_path = "$tmp/ghostty"

[templates.marta]
input_path = "${../../dotfiles/marta/Matugen.theme}"
output_path = "$tmp/marta"
EOF
      run ${lib.getExe pkgs.matugen} image ${defaultWallpaper} --type scheme-content --mode dark --config "$tmp/config.toml"
      if [ ! -e "$ghostty_out" ]; then
        run mkdir -p "$(dirname "$ghostty_out")"
        run cp "$tmp/ghostty" "$ghostty_out"
        run chmod u+w "$ghostty_out"
      fi
      if [ ! -e "$marta_out" ]; then
        run mkdir -p "$(dirname "$marta_out")"
        run cp "$tmp/marta" "$marta_out"
        run chmod u+w "$marta_out"
      fi
    fi
  '';

  launchd.agents.wallpaper-theme = {
    enable = true;
    config = {
      ProgramArguments = [ (lib.getExe wallpaperTheme) "--watch" ];
      WatchPaths = [ wallpaperStore ];
      RunAtLoad = true;
      ProcessType = "Background";
      ThrottleInterval = 5;
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/wallpaper-theme.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/wallpaper-theme.log";
    };
  };
}
