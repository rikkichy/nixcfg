{ config, pkgs, lib, spotifyPaletteTemplate, lazyvimPaletteTemplate, ... }:

let
  terminalColours = "${config.xdg.stateHome}/theme/terminal-colors.conf";

  template = input: output: {
    input_path = "${input}";
    output_path = output;
  };
  matugenConfig = (pkgs.formats.toml {}).generate "matugen-config.toml" {
    config.source_color_index = 0;
    templates = let cfg = config.xdg.configHome; in {
      quickshell = template ../../dotfiles/ricing/matugen/templates/quickshell.json "${cfg}/quickshell/colors.json";
      gtk3 = template ../../dotfiles/ricing/matugen/templates/gtk.css "${cfg}/gtk-3.0/gtk.css";
      gtk4 = template ../../dotfiles/ricing/matugen/templates/gtk4.css "${cfg}/gtk-4.0/gtk.css";
      thunar3 = template ../../dotfiles/ricing/matugen/templates/thunar.css "${cfg}/gtk-3.0/thunar.css";
      hypr = template ../../dotfiles/ricing/matugen/templates/hypr-scheme.lua "${cfg}/hypr/scheme/current.lua";
      hyprtoolkit = template ../../dotfiles/ricing/matugen/templates/hyprtoolkit.conf "${cfg}/hypr/hyprtoolkit.conf";
      terminal = template ../../../../common/dotfiles/matugen/templates/terminal-colors.conf terminalColours;
      btop = template ../../../../common/dotfiles/matugen/templates/btop.theme "${cfg}/btop/themes/wallpaper.theme" // {
        post_hook = "${pkgs.psmisc}/bin/killall -USR2 btop 2>/dev/null || true";
      };
      qt = template ../../dotfiles/ricing/matugen/templates/qt.colors "${cfg}/qtengine/scheme.colors";
      spotify = spotifyPaletteTemplate;
      lazyvim = lazyvimPaletteTemplate;
      obsidian = template ../../dotfiles/ricing/matugen/templates/obsidian.css "${cfg}/obsidian/matugen.css";
    };
  };

  defaultWallpaper = ../../dotfiles/ricing/default-wallpaper.png;

  wallpaperRecord = lib.escapeShellArg "${config.xdg.stateHome}/wallpaper/current";
  animatedRecord = lib.escapeShellArg "${config.xdg.stateHome}/wallpaper/animated";
  animatedCache = lib.escapeShellArg "${config.xdg.cacheHome}/animated-wallpaper";

  themeApply = pkgs.writeShellApplication {
    name = "theme-apply";
    runtimeInputs = [ pkgs.matugen pkgs.coreutils pkgs.hyprland pkgs.jq ];
    text = ''
      wallpaper="''${1:?usage: theme-apply <image>}"
      record=${wallpaperRecord}
      cfg=${lib.escapeShellArg config.xdg.configHome}

      matugen image "$wallpaper" \
        --type scheme-content \
        --mode dark \
        --config ${matugenConfig}

      colours=${terminalColours}
      if [ -r "$colours" ]; then
        declare -A seen=()
        out=""
        while IFS='=' read -r key value || [[ -n "$key" ]]; do
          case "$key" in
            foreground) slot=10 ;;
            background) slot=11 ;;
            cursor) slot=12 ;;
            selection) slot=17 ;;
            color[0-9]|color1[0-8]) slot="4;''${key#color}" ;;
            *) continue ;;
          esac
          [[ "$value" =~ ^[[:xdigit:]]{6}$ ]] || {
            printf 'Invalid terminal colour: %s\n' "$key" >&2
            exit 1
          }
          [[ -v seen[$key] ]] && continue
          seen[$key]=1
          printf -v sequence '\033]%s;rgb:%s/%s/%s\033\x5c' \
            "$slot" "''${value:0:2}" "''${value:2:2}" "''${value:4:2}"
          out+="$sequence"
        done < "$colours"

        dir=$(dirname "$colours")
        mkdir -p "$dir"
        seq_tmp=$(mktemp "$dir/.sequences.XXXXXX")
        printf '%s' "$out" > "$seq_tmp"
        mv -f "$seq_tmp" "$dir/sequences.txt"

        for pt in /dev/pts/[0-9]*; do
          [ -w "$pt" ] || continue
          printf '%s' "$out" > "$pt" 2>/dev/null || true
        done
      fi

      hypr_scheme="$cfg/hypr/scheme/current.lua"
      if [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && [ -r "$hypr_scheme" ]; then
        declare -A hc=()
        while IFS= read -r line; do
          if [[ "$line" =~ ^[[:space:]]*([a-zA-Z]+)[[:space:]]*=[[:space:]]*\"([[:xdigit:]]{6})\" ]]; then
            hc["''${BASH_REMATCH[1]}"]="''${BASH_REMATCH[2]}"
          fi
        done < "$hypr_scheme"
        if [[ -n "''${hc[primary]:-}" && -n "''${hc[onSurfaceVariant]:-}" && -n "''${hc[outline]:-}" && -n "''${hc[onPrimary]:-}" && -n "''${hc[secondary]:-}" && -n "''${hc[surfaceContainer]:-}" ]]; then
          batch="keyword general:col.active_border rgba(''${hc[primary]}e6)"
          batch+=";keyword general:col.inactive_border rgba(''${hc[onSurfaceVariant]}11)"
          batch+=";keyword group:col.border_active rgba(''${hc[primary]}e6)"
          batch+=";keyword group:col.border_inactive rgba(''${hc[onSurfaceVariant]}11)"
          batch+=";keyword group:col.border_locked_active rgba(''${hc[primary]}e6)"
          batch+=";keyword group:col.border_locked_inactive rgba(''${hc[onSurfaceVariant]}11)"
          batch+=";keyword group:groupbar:text_color rgb(''${hc[onPrimary]})"
          batch+=";keyword group:groupbar:col.active rgba(''${hc[primary]}d4)"
          batch+=";keyword group:groupbar:col.inactive rgba(''${hc[outline]}d4)"
          batch+=";keyword group:groupbar:col.locked_active rgba(''${hc[primary]}d4)"
          batch+=";keyword group:groupbar:col.locked_inactive rgba(''${hc[secondary]}d4)"
          batch+=";keyword misc:background_color rgb(''${hc[surfaceContainer]})"
          hyprctl --batch "$batch" >/dev/null 2>&1 || true
        fi
      fi

      obsidian_css="$cfg/obsidian/matugen.css"
      obsidian_cfg="$cfg/obsidian/obsidian.json"
      if [ -r "$obsidian_css" ] && [ -r "$obsidian_cfg" ]; then
        while IFS= read -r vault; do
          [ -n "$vault" ] || continue
          snippet="$vault/.obsidian/snippets/matugen.css"
          if [ -f "$snippet" ] && [ ! -L "$snippet" ]; then
            sdir=$(dirname "$snippet")
            stmp=$(mktemp "$sdir/.matugen.XXXXXX")
            cp "$obsidian_css" "$stmp"
            mv -f "$stmp" "$snippet"
          fi
        done < <(jq -r '.vaults // {} | .[].path // empty' "$obsidian_cfg" 2>/dev/null || true)
      fi

      rec_dir=$(dirname "$record")
      mkdir -p "$rec_dir"
      rec_tmp=$(mktemp "$rec_dir/.current.XXXXXX")
      printf '%s\n' "$wallpaper" > "$rec_tmp"
      mv -f "$rec_tmp" "$record"
    '';
  };

  wallpaperFrame = pkgs.writeShellApplication {
    name = "wallpaper-frame";
    runtimeInputs = [ pkgs.ffmpeg pkgs.coreutils ];
    text = ''
      mode=full
      case "''${1-}" in
        --preview-image|--preview-video) mode="$1"; shift ;;
      esac
      video="''${1:?usage: wallpaper-frame [--preview-image|--preview-video] SOURCE OUTPUT}"
      output="''${2:?usage: wallpaper-frame [--preview-image|--preview-video] SOURCE OUTPUT}"
      seek=(-ss 3)
      decode=()
      encode=()
      extension=png
      if [ "$mode" != full ]; then
        extension=jpg
        encode=(-vf scale=640:360:force_original_aspect_ratio=decrease:out_range=full -pix_fmt yuv420p -color_range pc -q:v 3)
        if [ "$mode" = --preview-image ]; then
          seek=()
        else
          decode=(-skip_frame nokey)
        fi
      fi
      if [ -s "$output" ] && [ ! "$video" -nt "$output" ]; then
        exit 0
      fi
      parent="''${output%/*}"
      mkdir -p -- "$parent"
      tmp=$(mktemp "$parent/.frame.XXXXXX.$extension")
      trap 'rm -f -- "$tmp"' EXIT
      if ! ffmpeg -y -loglevel error -filter_threads 1 "''${decode[@]}" "''${seek[@]}" \
        -threads 1 -i "$video" -frames:v 1 -threads 1 "''${encode[@]}" "$tmp" < /dev/null; then
        [ "$mode" = --preview-video ] || exit 1
        rm -f -- "$tmp"
      fi
      if [ ! -s "$tmp" ]; then
        ffmpeg -y -loglevel error -filter_threads 1 -threads 1 -i "$video" \
          -frames:v 1 -threads 1 "''${encode[@]}" "$tmp" < /dev/null || exit 1
      fi
      [ -s "$tmp" ] || exit 1
      mv -- "$tmp" "$output"
    '';
  };

  mkPicker = { name, defaultDir, ipcMode, extensions, cacheName, fallback ? null, label, preview, apply, runtimeInputs }:
    let
      extensionFilter = lib.concatMapStringsSep " -o " (ext: "-iname '*.${ext}'") extensions;
    in
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = with pkgs; [ quickshell jq coreutils findutils ] ++ runtimeInputs;
      text = ''
        chosen=""
        case "$#:''${1-}" in
          0:) dir="${defaultDir}" ;;
          2:--list) dir="$2" ;;
          3:--apply|3:--preview) chosen="$2"; dir="$3" ;;
          *) printf 'usage: ${name} [--list DIRECTORY | --preview PATH DIRECTORY | --apply PATH DIRECTORY]\n' >&2; exit 2 ;;
        esac
        IFS= read -r -d "" dir < <(realpath -m -z -- "$dir")
        if [ "$#" -eq 0 ]; then
          exec quickshell -c expressive ipc call desktop wallpaper ${ipcMode} "$dir"
        fi

        die() {
          echo "${name}: $1" >&2
          exit 1
        }

        scan_collection() {
          if [[ -d "$dir" ]]; then
            find "$dir" -mindepth 1 -name '.*' -type d -prune -o -type f \
              \( ${extensionFilter} \) -printf '%p\0%T@:%s\0'
            return
          fi
          local parent="$dir"
          while [[ ! -e "$parent" && "$parent" != / ]]; do
            parent="''${parent%/*}"
            parent="''${parent:-/}"
          done
          [[ -d "$parent" && -x "$parent" ]] || die "Cannot read collection $dir"
        }

        fallback=${lib.escapeShellArg (if fallback == null then "" else "${fallback}")}
        prefix="''${dir%/}/"
        empty=false
        if [[ "$1" == --list || ( -n "$fallback" && "$chosen" == "$fallback" ) ]]; then
          exec {scan_fd}< <(scan_collection)
          scan_pid=$!
          mapfile -d "" -t files <&"$scan_fd"
          exec {scan_fd}<&-
          wait "$scan_pid" || die "Cannot read collection $dir"
          if [[ ! -v files[0] ]]; then
            [[ -n "$fallback" ]] || die "No videos in $dir"
            empty=true
            files=("$fallback" builtin)
          fi
        fi

        if [[ "$1" != --list ]]; then
          if [[ -n "$fallback" && "$chosen" == "$fallback" ]]; then
            "$empty" || die "Selection is no longer in $dir"
            revision=builtin
          else
            relative="''${chosen#"$prefix"}"
            [[ "$chosen" == "$prefix"* && -n "$relative" && "/$relative" != */.*/* ]] \
              || die "Selection is no longer in $dir"
            if ! IFS= read -r -d "" canonical < <(realpath -e -z -- "$chosen") || [[ "$chosen" != "$canonical" ]]; then
              die "Selection is no longer in $dir"
            fi
            revision=$(find "$chosen" -maxdepth 0 -type f \( ${extensionFilter} \) -printf '%T@:%s')
            [[ -n "$revision" ]] || die "Selection is no longer in $dir"
          fi
          if [[ "$1" == --apply ]]; then
            ${apply}
            exit 0
          fi
        fi

        cache="''${XDG_CACHE_HOME:-${config.xdg.cacheHome}}/${cacheName}/thumbs/v2"
        IFS= read -r -d "" cache < <(realpath -m -z -- "$cache")
        key=$(printf '%s' "$dir" | sha256sum)
        cache="$cache/''${key%% *}"

        if [ "$1" = --list ]; then
          for ((i = 0; i < ''${#files[@]}; i += 2)); do
            f="''${files[$i]}"
            listed_revision="''${files[$((i + 1))]}"
            preview="$cache/''${f#"$prefix"}/$listed_revision.jpg"
            if [ ! -s "$preview" ] || [ "$f" -nt "$preview" ]; then preview=""; fi
            printf '%s\0%s\0%s\0' "$f" "$listed_revision" "$preview"
          done | jq -Rs --argjson builtin "$empty" --arg dir "$prefix" '
            [split("\u0000") | .[:-1] | range(0; length; 3) as $i |
              (.[$i] | ltrimstr($dir) | split("/")) as $parts |
              {name: (if $builtin then "Built-in default" else
                 ($parts[-1] | ${label}) as $base |
                 if ($parts | length) > 1 then ($parts[:-1] | join(" / ")) + " · " + $base else $base end end),
               path: .[$i], preview: .[$i + 2], revision: .[$i + 1]}] | sort_by(.path)'
          exit 0
        fi

        preview="$cache/''${chosen#"$prefix"}/$revision.jpg"
        ${preview}
        jq -n --arg preview "$preview" --arg revision "$revision" '{preview: $preview, revision: $revision}'
      '';
    };
in
{
  _module.args.terminalColours = terminalColours;

  home.packages = lib.mkAfter [
    (mkPicker {
      name = "wpp";
      defaultDir = "\${WALLPAPER_DIR:-$HOME/Pictures/Wallpapers}";
      ipcMode = "wallpapers";
      extensions = [ "jpg" "jpeg" "png" "webp" ];
      cacheName = "wallpaper";
      fallback = defaultWallpaper;
      label = ".";
      preview = ''
        ${wallpaperFrame}/bin/wallpaper-frame --preview-image "$chosen" "$preview"
      '';
      apply = ''
        awww img --resize crop --transition-type none "$chosen"
        systemctl --user stop animated-wallpaper.service
        rm -f ${animatedRecord}
        theme-apply "$chosen"
      '';
      runtimeInputs = [ pkgs.systemd pkgs.awww themeApply ];
    })
    (mkPicker {
      name = "awpp";
      defaultDir = "\${ANIMATED_WALLPAPER_DIR:-$HOME/Videos/Animated Wallpapers}";
      ipcMode = "animated-wallpapers";
      extensions = [ "mp4" "webm" "mkv" "mov" "gif" ];
      cacheName = "animated-wallpaper";
      label = ''sub("\\.[^.]*$"; "")'';
      preview = ''
        ${wallpaperFrame}/bin/wallpaper-frame --preview-video "$chosen" "$preview" \
          || die "Could not preview $chosen"
      '';
      apply = ''
        record=${animatedRecord}
        frames=${animatedCache}
        key=$(printf '%s' "$chosen" | sha256sum)
        frame="$frames/''${key%% *}.png"

        wallpaper-frame "$chosen" "$frame"

        rec_dir=$(dirname "$record")
        mkdir -p "$rec_dir"
        rec_tmp=$(mktemp "$rec_dir/.animated.XXXXXX")
        printf '%s\n' "$chosen" > "$rec_tmp"
        mv -f "$rec_tmp" "$record"
        systemctl --user restart animated-wallpaper.service

        awww img --resize crop --transition-type none "$frame"
        theme-apply "$frame"
      '';
      runtimeInputs = [ wallpaperFrame pkgs.systemd pkgs.awww themeApply ];
    })
  ];

  services.awww.enable = true;

  systemd.user.services.awww = {
    Unit = {
      Before = [ "wallpaper-restore.service" ];
    };
    Service = {
      PrivateUsers = true;
      ProtectSystem = "strict";
      ProtectHome = "read-only";
      PrivateTmp = true;
      NoNewPrivileges = true;
      CapabilityBoundingSet = "";
      AmbientCapabilities = "";
      RestrictAddressFamilies = [ "AF_UNIX" ];
      Environment = [ "XDG_CACHE_HOME=${config.xdg.cacheHome}" ];
      ExecStartPre = "+${pkgs.coreutils}/bin/mkdir -p -- ${lib.escapeShellArg "${config.xdg.cacheHome}/awww"}";
      ReadWritePaths = [
        "${config.xdg.cacheHome}/awww"
        "%t"
      ];
      InaccessiblePaths = [
        "-${config.home.homeDirectory}/.ssh"
        "-${config.home.homeDirectory}/.gnupg"
        "-${config.xdg.configHome}/sops"
        "-/run/secrets"
        "-/run/secrets-for-users"
        "-%t/gnupg"
        "-%t/keyring"
      ];
      ExecStartPost = toString (pkgs.writeShellScript "awww-ready" ''
        for attempt in $(${pkgs.coreutils}/bin/seq 1 100); do
          ${pkgs.awww}/bin/awww query >/dev/null 2>&1 && exit 0
          ${pkgs.coreutils}/bin/sleep 0.1
        done
        exit 1
      '');
      Slice = "session.slice";
    };
  };

  systemd.user.services.wallpaper-restore = {
    Unit = {
      Description = "Restore the wallpaper and regenerate application palettes";
      PartOf = [ "graphical-session.target" ];
      Requires = [ "awww.service" ];
      After = [ "graphical-session.target" "awww.service" ];
      X-Restart-Triggers = [ "${matugenConfig}" "${themeApply}" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = toString (pkgs.writeShellScript "wallpaper-restore" ''
        set -eu
        record=${wallpaperRecord}
        wallpaper=${defaultWallpaper}
        if [ -r "$record" ]; then
          saved=$(cat "$record" && printf '.')
          saved=''${saved%.}
          saved=''${saved%$'\n'}
          [ ! -e "$saved" ] || wallpaper="$saved"
        fi
        ${pkgs.awww}/bin/awww img --resize crop --transition-type none "$wallpaper"
        exec ${themeApply}/bin/theme-apply "$wallpaper"
      '');
      TimeoutStartSec = "60s";
      Slice = "session.slice";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.services.animated-wallpaper = {
    Unit = {
      Description = "Play the animated wallpaper";
      ConditionFileNotEmpty = "${config.xdg.stateHome}/wallpaper/animated";
      PartOf = [ "graphical-session.target" ];
      After = [
        "graphical-session.target"
        "awww.service"
      ];
    };
    Service = {
      ExecStart = toString (pkgs.writeShellScript "animated-wallpaper" ''
        set -eu
        video=$(cat ${animatedRecord} && printf '.')
        video=''${video%.}
        video=''${video%$'\n'}
        [ -e "$video" ] || exit 0
        exec ${pkgs.mpvpaper}/bin/mpvpaper -p -l bottom \
          -o "no-audio loop-file=inf hwdec=auto panscan=1.0" '*' "$video"
      '');
      Restart = "on-failure";
      RestartSec = "5s";
      Slice = "session.slice";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.tmpfiles.rules = [
    "e ${config.xdg.cacheHome}/wallpaper/thumbs - - - 30d -"
    "e ${config.xdg.cacheHome}/animated-wallpaper/thumbs - - - 30d -"
  ];

  xdg.configFile = {
    "matugen/config.toml".source = matugenConfig;
  };
}
