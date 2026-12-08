# nix — Desktop Linux

Host `nix`: Ryzen 9 9950X3D, RTX 3090, 32 GB DDR5-6000, MSI X870 Gaming Plus WiFi, user `ri`, checkout `/etc/nixos`.
Related: [nix-security.md](nix-security.md) · [nix-networking.md](nix-networking.md) · [install.md](install.md) · [shared.md](shared.md).

## Rebuilds and caches (`hosts/nix/modules/system/nix.nix`)

- Substituters: `https://mirror.yandex.ru/nixos?priority=39` (`cache.nixos.org-1` key), official cache (40), and `https://cache.lantian.pub/lantian` (41, for `nix-cachyos-kernel`'s `linux-cachyos-eac`, `systemd-boot-cachyos-signed`, and `systemd-with-signed-bootloader`). Keep `nix-cachyos-kernel` without `nixpkgs.follows`.
- `max-jobs = 2`, `cores = 8`, `fsync-store-paths = true`, `auto-optimise-store = false` (`stalled-download-timeout = 20` comes from `common/modules/nixos-mihomo.nix`).
- Stage EAC kernel/NVIDIA updates with `nh os boot --no-rom /etc/nixos --hostname nix --no-update-lock-file` (tripped by `system.switch.inhibitors.cachyos-eac`); ordinary userspace switches use `nh os switch --no-rom`.
- Prebuild without local compilation: `nh os build --no-rom path:/etc/nixos --hostname nix --no-update-lock-file --max-jobs 0 --out-link ~/.local/state/nixcfg-next`.
- `nh` reads tracked/intent-to-add files in Git; new source files need `git add -N` (or `path:/etc/nixos`).

## Hardware, display, audio, and lighting

- **CPU/kernel** (`hosts/nix/hardware-policy.nix`, [reference/services-performance.md](reference/services-performance.md)): `amd_x3d_mode=cache` via udev `DRIVER=="amd_x3d_vcache"`; `amd_pstate=active` with `powersave` governor + `performance` EPP; `ananicy-cpp` with CachyOS rules; `ntsync` loaded in `gaming.nix`.
- **TCL 27X3B display**: opt-in `hosts/nix/dotfiles/ricing/hypr/hyprland/tcl-27x3b.lua` loaded from `~/.config/hypr-user/hypr-user.lua` (`require("hyprland.tcl-27x3b")`, `hyprctl reload`). Targets 2560×1440 @ 280 Hz 10-bit (`XBGR2101010`), SDR default with auto-HDR (Chrome excluded to prevent fullscreen blanking), VRR off globally (`misc.vrr = 0`; Hyprland 0.57.2 may skip VRR-only reload edits until display reconnect).
- **Audio (`hosts/nix/modules/system/audio.nix`)**: Solid State Logic SSL 2+ MkII uses ACP `Analog Surround 2.1 Output + Analog Surround 7.1 Input` with UCM disabled (pinned `alsa-ucm-conf` misidentifies channel counts). WirePlumber pins mono `ssl_mic` (`SSL Mic (Input 1)`, `priority.session = 2500` so it wins default source after USB replug) to physical `capture_FL` so Discord does not capture the 7.1 loopback channels; `ssl_mic` stays silent when unplugged without falling back. `keybinds.lua` binds `XF86Audio*` volume/mute/media keys. Diagnostic: `wpctl status; pw-link -l | grep -F -C 2 'capture.ssl_mic:'`.
- **RGB (`hosts/nix/lighting.nix`)**: root-only `openrgb-off` (`Type=exec`, 60 s bound, build-time detector allowlist limited to `ENE SMBus DRAM`, `Gainward GeForce RTX 3090 Phoenix`, `MSI Mystic Light X870`) turns off RAM/GPU/board lighting at boot and after suspend/hibernate/hybrid-sleep wake without blocking login.

## Applications, packages, and services

- **Packaging quirks (`hosts/nix/pkgs/`, `applications.nix`)**:
  - `appimageTools.wrapType2`: use function form `finalAttrs.contents` in `extraInstallCommands`, never a second `appimageTools.extract`.
  - `programs.localsend.package`: overrides library path/wrapper because pinned Dart hook quotes zlib path and leaves `$out` unexpanded for its Rust lib; remove when fixed upstream.
  - `programs.obs-studio`: CUDA enabled; `enableVirtualCamera` stays off because `cachyos-eac` rejects unsigned `v4l2loopback`.
  - `xdg.desktopEntries` install under `/etc/profiles/per-user/ri/share/applications` even with `xdg.enable = false`.
  - VTube Studio + Shoost (`steam_app_1325860`) and VBridger (`steam_app_1898830`) have `render_unfocused` and 60 FPS cap in `hyprland/{rules,misc}.lua`.
- **File manager (Thunar)**: requires `services.tumbler` (thumbnails) and `programs.xfconf` (settings); missing either fails silently. GNOME session services are absent, so GNOME/Nautilus portal activation stalls for the 25 s D-Bus timeout (`org.freedesktop.FileManager1.ShowItems` / `org.freedesktop.portal.Settings`), whereas direct startup is <1 s; check `journalctl --user`. Sidebar bookmarks are read-only store symlinks via `gtk.gtk3.bookmarks` (`force = true`); other settings use `xfconf.settings.thunar` (reapplied on switch; inspect binary properties via `strings .thunar-wrapped | grep -E '^(misc|last|hidden)-'`, `xfconf-query -c thunar -lv`).
- **osu!lazer (`hosts/nix/modules/home/applications.nix`, `hosts/nix/dotfiles/gaming/osu/`)**: `osu!framework`'s `CreateFileSafely` unlinks symlinks before moving temp files, so `game.ini` and `input.json` cannot be Home Manager symlinks; `home.activation.osuSettings` copies them absent-only. `game.ini` intentionally excludes OAuth `Token`, `Username`, `Skin`/`Ruleset` GUIDs, and bookkeeping fields; `input.json` requires `$type` first in each object; `framework.ini` and binary `client.realm` (keybinds/skins/scores) are never seeded. `hosts/nix/modules/system/gaming.nix` declares `application/x-osu-*` MIME types; `x-scheme-handler/osu` handles `osu://` links.
- **Fortnite & Heroic (`hosts/nix/modules/system/gaming.nix`, `anticheat.nix`)**: Fortnite runs through `heroic` on DirectX 12 (DX11/Performance mode froze on RTX 3090 with `Xid 109 CTX SWITCH TIMEOUT`, NVIDIA open-gpu-kernel-modules #1409). Uses default `cachyos-eac` + `services.epic-eac`. Epic's setup installs `/usr/local/bin/easyanticheat_eos`, `/usr/lib/systemd/system/easyanticheat_eos.*`, and `/var/lib/easyanticheat_eos` (all persisted in `impermanence.nix`; run unpatched via `nix-ld`). Manual install fallback: `curl -fLo /tmp/easyanticheat_eos_setup https://modules-cdn.eac-prod.on.epicgames.com/service/linux_x64/easyanticheat_eos_setup; and chmod +x /tmp/easyanticheat_eos_setup; and sudo /tmp/easyanticheat_eos_setup install standalone --uid=(id -u)`.
- **Waydroid (`hosts/nix/pkgs/waydroid.nix`, `applications.nix`)**: pinned `waydroid-nvidia` v0.2.0 (LineageOS 20 / Android 13 only; ANGLE on NVK against open NVIDIA module) + pinned `libndk_translation` ARM overlay mounted from Nix store (`mount_overlays = True` in `/var/lib/waydroid/waydroid.cfg`). `/var/lib/waydroid-nvidia` is a tmpfiles symlink into `/var/lib/waydroid` so vendor image renames stay on one mount. Rerun `sudo waydroid-nvidia-setup` (also available in Quickshell Tools) after every NVIDIA driver update + reboot; `session-health-check` alerts at login if `waydroid-container.service`, `xfs_scrub*`, or `sbctl-cert-expiry-check.service` failed. `waydroid-pinch` (`hosts/nix/pkgs/waydroid-pinch/`) runs a uinput touchscreen + transparent layer-shell overlay triggered on `$XDG_RUNTIME_DIR/waydroid-pinch.sock` by left Alt in `keybinds.lua` (takes pointer so mouse motion does not cancel Android touch; binds `wl_compositor` v4 / `damage_buffer`).
- **Docker**: socket-activated (`enableOnBoot = false`), weekly `autoPrune`.
- **Flatpak & OpenDeck**: timer-driven `flatpak-bootstrap` (`dl.flathub.org`, 10 min timeout, skips already-installed apps) installs `org.vinegarhq.Sober` and `me.amankhanna.opendeck`. Daily `flatpak-update` (ordered after `flatpak-bootstrap`, 10 min timeout) updates apps and removes unused runtimes; both notify via `notify-failure@` on failure. `opendeck` starts via `graphical-session.target` with Discord IPC socket-proxy grant; see [reference/opendeck.md](reference/opendeck.md).
- **Filen sync & user maintenance (`hosts/nix/modules/home/applications.nix`)**: `filen-sync` uses Rust `common/pkgs/filen.nix` (`--no-input`, gated on `.nixcfg-sync-enabled` in `~/.config/filen-cli`, wired to `notify-failure@`). Weekly `trash-empty` (30 days) and passive `fwupd-check` (`fwupdmgr get-updates --no-unify`, never auto-flashes) timers run under `session.slice`; `systemd.user.tmpfiles.rules` ensures media/game folders; `impermanence.nix` persists `/var/cache/fwupd` and `flake.nix` sets `backupFileExtension = "before-home-manager"`.
- **Service disables**: `speechd` and `ModemManager` are disabled; Blueman tray is suppressed via `~/.config/autostart/blueman.desktop` (`Hidden=true`) while `blueman-manager` and BlueZ/MPRIS stay available.

## Subsystem references

- [reference/hyprland.md](reference/hyprland.md) — Hyprland Lua 0.55+/0.56/0.57, RE2 rules, tearing/direct scanout, `hyprsunset`, `hyprshot`
- [reference/quickshell.md](reference/quickshell.md) — Quickshell QML APIs, launcher/GIO bridge, `ScriptModel`/socket crash boundaries, preview isolation
- [reference/wallpapers.md](reference/wallpapers.md) — `wpp`/`awpp` IPC, `awww` `PrivateUsers` sandbox, `mpvpaper` bottom layer, `wallpaper-frame`
- [reference/palettes.md](reference/palettes.md) — Matugen writable outputs, `base16` quirks, Foot OSC sequences, fonts, `bibata-cursors`
- [reference/browser.md](reference/browser.md) — Chrome managed policies, uBlock Origin Lite, `chrome-profile.nix` seed, single-instance apps
- [reference/opendeck.md](reference/opendeck.md) — Flatpak sandbox boundaries, Discord IPC relay, GUI-owned profiles
- [reference/mihomo.md](reference/mihomo.md) — Rust renderer, split-routing template, nftables egress guard, `vpn` CLI
- [reference/services-performance.md](reference/services-performance.md) — UWSM polkit/PC/SC, XFS store durability, 9950X3D scheduling, allocator/systemd rules
