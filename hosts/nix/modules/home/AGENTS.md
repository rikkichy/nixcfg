# Linux desktop Home Manager (`nix`)

Owns host `nix` user integrations. References: [docs/nix.md](../../../../docs/nix.md) · [common/AGENTS.md](../../../../common/AGENTS.md).

## Application state

- `applications.nix` owns MIME defaults, Thunar bookmarks/xfconf, absent-only osu!/Audacity/Discord Phoenix seeds, `filen-sync`, and `waydroid-pinch`. Keep app-owned writable configs (`osu!` `game.ini`/`input.json`, Discord Phoenix `device_prefs.json`) absent-only, never store symlinks; never seed `framework.ini`, `client.realm`, cookies, or credentials.
- Measure real window class before changing `StartupWMClass`; use disposable profiles for browser previews ([browser reference](../../../../docs/reference/browser.md)).
- Keep OpenDeck profile JSON GUI-owned and preserve its `opendeck-discord-ipc` socket-proxy grant ([opendeck reference](../../../../docs/reference/opendeck.md)).

## Shell, launcher, and theming

- `quickshell.nix` owns service, GIO helper (`desktop-apps.py`), Foot XDG terminal, QML store deployment + restart trigger, and live `~/.config/hypr` symlink; `desktop-tools.nix` owns tool/maintenance desktop entries. Read [quickshell reference](../../../../docs/reference/quickshell.md) and [hyprland reference](../../../../docs/reference/hyprland.md) before changing them.
- `matugen.nix` owns palette outputs, `wpp`/`awpp`, and wallpaper services; `foot.nix` consumes OSC sequences. Read [wallpapers reference](../../../../docs/reference/wallpapers.md) and [palettes reference](../../../../docs/reference/palettes.md).
- Keep generated palettes writable, `source_color_index = 0`, separate GTK3/GTK4 outputs, critical apply steps outside Matugen hooks, `awww`-only `PrivateUsers` sandbox, `mpvpaper -l bottom`, and static `bibata-cursors`.
- Isolate any compositor/Quickshell preview on a nested Hyprland + private D-Bus session and restore activation environments on exit.
