{ config, inputs, pkgs, lib, ... }:

let
  filen = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.filen;
  filenConfigDir = "${config.xdg.configHome}/filen-cli";
  filenSyncPairs = pkgs.writeText "filen-sync-pairs.json" (builtins.toJSON [
    {
      local = "${config.home.homeDirectory}/Pictures/Wallpapers";
      remote = "/Sync/Pictures/Wallpapers";
      mode = "twoWay";
      excludeDotFiles = true;
    }
    {
      local = "${config.home.homeDirectory}/Videos/Animated Wallpapers";
      remote = "/Sync/Videos/AnimatedWallpapers";
      mode = "twoWay";
      excludeDotFiles = true;
    }
  ]);

  audacitySeed = pkgs.writeText "Audacity4.ini" (lib.generators.toINI { } {
    application = {
      hasCompletedFirstLaunchSetup = true;
      welcomeDialogShowOnStartup = false;
      welcomeDialogLastShownVersion = "9999";
      checkForUpdate = false;
    };
    project = {
      shouldAskSaveLocationType = false;
      lastUsedSaveLocationType = 1;
    };
    importexport.askExportLocationType = false;
    trackedit.deleteBehavior = 1;
    ui."application\\startup\\showSplashScreen" = false;
  });

  discordPhoenixSeed = pkgs.writeText "discord-phoenix-device_prefs.json" (builtins.toJSON {
    "libdiscord.device_prefs.version" = "1";
    "libdiscord.voice.input_profile" = builtins.toJSON "studio";
    "libdiscord.voice.input_mode" = builtins.toJSON {
      push_to_talk = false;
      vad_threshold_db = -62;
      vad_auto_threshold = false;
      vad_use_krisp = true;
      ptt_release_delay_ms = 20;
    };
    "libdiscord.voice.preferences" = builtins.toJSON {
      input_profile = "studio";
      input_mode = {
        push_to_talk = false;
        vad_threshold_db = -62;
        vad_auto_threshold = false;
        vad_use_krisp = true;
        ptt_release_delay_ms = 20;
      };
      processing = {
        echo_cancellation = false;
        noise_suppression = false;
        noise_cancellation = false;
        automatic_gain_control = false;
      };
      input_device = "default";
      output_device = null;
      camera = null;
      input_volume = 100.0;
      output_volume = 100.0;
      attenuation = {
        percent = 0;
        when_self_speaks = false;
        when_others_speak = true;
      };
      qos = false;
    };
    "desktop.voice" = builtins.toJSON {
      push_to_talk = false;
      ptt_keys = [ ];
      noise_cancellation = false;
      noise_suppression = false;
      input_profile = "studio";
      echo_cancellation = false;
      automatic_gain_control = false;
      disabled_sounds = [ ];
      output_volume = 100.0;
      pause_self_stream_preview_when_unfocused = true;
      bypass_system_input_processing = true;
      audio_subsystem = "experimental";
      audio_device_suggestions = false;
      open_h264 = true;
      experimental_soundshare = null;
      remember_last_view = false;
      last_view_grid = false;
      stream_info_overlay = false;
      video_guard_banner_dismissed = false;
      voice_participants_hidden = [ ];
    };
  });
in

{
  home.activation.osuSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    osudir="${config.home.homeDirectory}/.local/share/osu"
    run mkdir -p "$osudir"
    for f in game.ini input.json; do
      if [ ! -e "$osudir/$f" ]; then
        run cp ${../../dotfiles/gaming/osu}/"$f" "$osudir/$f"
        run chmod u+w "$osudir/$f"
      fi
    done
  '';

  home.activation.audacitySettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    audacityini="${config.xdg.configHome}/Audacity/Audacity4.ini"
    if [ ! -e "$audacityini" ]; then
      run install -Dm644 ${audacitySeed} "$audacityini"
    fi
  '';

  home.activation.discordPhoenixSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    phoenixprefs="${config.xdg.dataHome}/discord-phoenix/device_prefs.json"
    if [ ! -e "$phoenixprefs" ]; then
      run install -Dm600 ${discordPhoenixSeed} "$phoenixprefs"
    fi
  '';

  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

  gtk = {
    enable = true;
    theme = {
      name = "adw-gtk3-dark";
      package = pkgs.adw-gtk3;
    };
    gtk2.enable = false;
    iconTheme = {
      name = "Mignon-pastel-dark";
      package = pkgs.mignon-icon-theme;
    };
    gtk3 = {
      extraConfig.gtk-application-prefer-dark-theme = 0;
      bookmarks = [
        "file://${config.home.homeDirectory}/Pictures/Screenshots"
        "file://${config.home.homeDirectory}/Documents"
        "file://${config.home.homeDirectory}/Downloads"
        "file://${config.home.homeDirectory}/GamesExternal"
      ];
    };
  };

  services.mpris-proxy.enable = true;

  xfconf.settings.thunar = {
    last-menubar-visible = false;
    hidden-bookmarks = [
      "file://${config.home.homeDirectory}/Desktop"
      "recent:///"
    ];
  };

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = "google-chrome.desktop";
      "x-scheme-handler/http" = "google-chrome.desktop";
      "x-scheme-handler/https" = "google-chrome.desktop";
      "x-scheme-handler/about" = "google-chrome.desktop";
      "x-scheme-handler/unknown" = "google-chrome.desktop";
      "inode/directory" = "thunar.desktop";
      "video/mp4" = "mpv.desktop";
      "video/x-matroska" = "mpv.desktop";
      "audio/mpeg" = "mpv.desktop";
    }
    // lib.genAttrs [
      "image/png"
      "image/jpeg"
      "image/gif"
      "image/webp"
      "image/avif"
      "image/heic"
      "image/heif"
      "image/jxl"
      "image/bmp"
      "image/tiff"
      "image/svg+xml"
    ] (_: "swayimg.desktop")
    // lib.genAttrs [
      "application/x-osu-beatmap"
      "application/x-osu-storyboard"
      "application/x-osu-skin-archive"
      "application/x-osu-beatmap-archive"
      "application/x-osu-replay"
      "x-scheme-handler/osu"
    ] (_: "osu!.desktop");
  };

  systemd.user.services.tg-ws-proxy = {
    Unit = {
      Description = "Local MTProto proxy for Telegram";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    Service = {
      StateDirectory = "tg-ws-proxy";
      StateDirectoryMode = "0700";
      ExecStart = toString (pkgs.writeShellScript "tg-ws-proxy-start" ''
        set -eu
        dir="$STATE_DIRECTORY"
        if [ ! -s "$dir/secret" ]; then
          ${pkgs.openssl}/bin/openssl rand -hex 16 > "$dir/secret"
          chmod 600 "$dir/secret"
        fi
        exec ${pkgs.tg-ws-proxy}/bin/tg-ws-proxy \
          --host 127.0.0.1 --port 1443 --secret "$(cat "$dir/secret")"
      '');
      Restart = "on-failure";
      RestartSec = "5s";
      Slice = "session.slice";
    };
    Install.WantedBy = [ "default.target" ];
  };

  systemd.user.services.waydroid-pinch = {
    Unit = {
      Description = "Virtual touchscreen for Waydroid pinch zoom";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = lib.getExe pkgs.waydroid-pinch;
      Restart = "on-failure";
      Slice = "session.slice";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.services.filen-sync = {
    Unit = {
      Description = "Filen two-way sync";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      ConditionPathExists = "${filenConfigDir}/.nixcfg-sync-enabled";
      OnFailure = [ "notify-failure@%n.service" ];
    };
    Service = {
      ExecStart = "${lib.getExe filen} --no-input --quiet sync ${filenSyncPairs}";
      WorkingDirectory = filenConfigDir;
      Environment = [ "XDG_CONFIG_HOME=${config.xdg.configHome}" ];
      Restart = "on-failure";
      RestartPreventExitStatus = 2;
      RestartSec = "30s";
      Slice = "session.slice";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.services."notify-failure@" = {
    Unit.Description = "Desktop notification for failed user unit %i";
    Service = {
      Type = "oneshot";
      ExecStart = toString (pkgs.writeShellScript "notify-failure" ''
        set -eu
        unit="''${1:-unknown}"
        ${pkgs.libnotify}/bin/notify-send -u critical -a System -i dialog-error-symbolic \
          "Service failed: $unit" "Inspect with: journalctl --user -u $unit -n 30" || true
      '') + " %i";
      Slice = "session.slice";
    };
  };

  systemd.user.services.trash-empty = {
    Unit.Description = "Prune trash older than 30 days";
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.trash-cli}/bin/trash-empty 30";
      Slice = "session.slice";
    };
  };
  systemd.user.timers.trash-empty = {
    Unit.Description = "Weekly trash cleanup";
    Timer = {
      OnCalendar = "weekly";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };

  systemd.user.services.session-health-check = {
    Unit = {
      Description = "Check critical system unit health at login";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = toString (pkgs.writeShellScript "session-health-check" ''
        set -eu
        failed=$(${pkgs.systemd}/bin/systemctl list-units --failed --no-legend --plain 2>/dev/null || true)
        if printf '%s\n' "$failed" | ${pkgs.gnugrep}/bin/grep -qE '^xfs_scrub'; then
          ${pkgs.libnotify}/bin/notify-send -u critical -a Storage -i drive-harddisk-symbolic \
            "XFS scrub failure" "Inspect failed units: systemctl --failed" || true
        fi
        if ${pkgs.systemd}/bin/systemctl is-failed --quiet waydroid-container.service; then
          ${pkgs.libnotify}/bin/notify-send -u normal -a Waydroid -i dialog-warning-symbolic \
            "Waydroid container failed" "If NVIDIA updated, run Waydroid NVIDIA setup from Tools" || true
        fi
        if ${pkgs.systemd}/bin/systemctl is-failed --quiet sbctl-cert-expiry-check.service; then
          ${pkgs.libnotify}/bin/notify-send -u critical -a Security -i dialog-warning-symbolic \
            "Secure Boot certificate expiring soon" "Inspect with: sudo nixcfg-secureboot-setup --status" || true
        fi
      '');
      Slice = "session.slice";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.services.fwupd-check = {
    Unit.Description = "Notify when passive firmware updates are available";
    Service = {
      Type = "oneshot";
      ExecStart = toString (pkgs.writeShellScript "fwupd-check" ''
        set -u
        out=$(${pkgs.fwupd}/bin/fwupdmgr get-updates --no-unify 2>/dev/null)
        rc=$?
        if [ "$rc" -eq 0 ] && [ -n "$out" ]; then
          ${pkgs.libnotify}/bin/notify-send -u low -a Firmware -i software-update-available-symbolic \
            "Firmware updates available" "Review manually with: fwupdmgr get-updates" || true
        fi
      '');
      Slice = "session.slice";
    };
  };
  systemd.user.timers.fwupd-check = {
    Unit.Description = "Weekly passive firmware update check";
    Timer = {
      OnCalendar = "weekly";
      RandomizedDelaySec = "30min";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };

  systemd.user.tmpfiles.rules = [
    "d ${config.home.homeDirectory}/Pictures/Screenshots 0755 - - -"
    "d ${config.home.homeDirectory}/Pictures/Wallpapers 0755 - - -"
    ''d "${config.home.homeDirectory}/Videos/Animated Wallpapers" 0755 - - -''
    "d ${config.home.homeDirectory}/GamesExternal 0755 - - -"
  ];

  xdg.configFile = {
    "filen-cli/nixcfg-sync-pairs.json".source = filenSyncPairs;

    "qtengine/config.json" = {
      force = true;
      text = builtins.toJSON {
        theme = {
          colorScheme = "${config.home.homeDirectory}/.config/qtengine/scheme.colors";
          iconTheme = config.gtk.iconTheme.name;
          style = "Darkly";
          font = { family = "Google Sans Flex"; size = 12; weight = -1; };
          fontFixed = { family = "DepartureMono Nerd Font"; size = 12; weight = -1; };
        };
        misc = {
          menusHaveIcons = true;
          singleClickActivate = false;
          shortcutsForContextMenus = true;
        };
      };
    };

    "gtk-3.0/bookmarks".force = true;
  };
}
