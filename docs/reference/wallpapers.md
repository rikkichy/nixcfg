# Linux Wallpapers Reference

Owner: `hosts/nix/modules/home/matugen.nix`; default image: `hosts/nix/dotfiles/ricing/default-wallpaper.png`.

## Apply state machine (`wpp`, `awpp`, `wallpaper-restore`, `theme-apply`)

- `wpp` (`~/Pictures/Wallpapers`) and `awpp` (`~/Videos/Animated Wallpapers`) call `desktop wallpaper MODE DIRECTORY` IPC.
- Helper flags: `--list DIRECTORY` (recursive, skips hidden dirs like `.filen.trash.local`, returns metadata JSON `{name,path,preview,revision}` without decoding), `--preview PATH DIRECTORY` (640×360 JPEG under `~/.cache/{wallpaper,animated-wallpaper}/thumbs/v2` keyed by collection hash + relative path + mtime/size), `--apply PATH DIRECTORY` (revalidates collection membership). Built-in default is eligible only when collection is missing/empty.
- **Ordering**: display/playback succeeds **before** theming (`theme-apply`: Matugen palettes → Foot OSC sequences → write `~/.local/state/wallpaper/current`). Never move critical steps into Matugen hooks (Matugen 4.2 logs hook errors but exits 0).
- `services.awww` (`awww-daemon`) extends `ExecStartPost` with a bounded `awww query` readiness wait; `wallpaper-restore.service` requires and starts after it and always regenerates palettes from the recorded image (falling back to default if missing/corrupt).
- **Animated wallpapers (`awpp`, `animated-wallpaper.service`)**:
  - `mpvpaper` and `awww` both default to the `background` layer; `mpvpaper -l bottom` puts video above the still and below windows regardless of startup order.
  - `wallpaper-frame VIDEO OUTPUT` extracts a full-res backing PNG at 3 s (retrying at 0 s if empty) via atomic staging beside destination; `--preview-image`/`--preview-video` emit full-range `yuv420p` JPEGs (keyframe-only at 3 s).
  - `awpp` extracts backing frame, records video, restarts `animated-wallpaper.service`, then themes. `wpp` waits for `awww` to accept the still, stops playback (fatal if stop fails, retaining animated record), removes animated record, then themes.

## `awww.service` sandbox

- Only `awww.service` is sandboxed (never copy onto `theme-apply`, `wallpaper-restore`, or `mpvpaper`, which need writable config/state or GPU media access).
- Uses `PrivateUsers=true` (requires unprivileged user namespaces) + `ProtectSystem=strict`, `ProtectHome=read-only`, `PrivateTmp=true`, `NoNewPrivileges=true`, empty capabilities, `RestrictAddressFamilies=AF_UNIX`.
- Writable allowlist: `${config.xdg.cacheHome}/awww` (created pre-sandbox by `+mkdir -p` in `ExecStartPre`; keep whole dir writable for awww's versioned cache cleanup) and `%t` (parent runtime dir must stay writable for `$XDG_RUNTIME_DIR/<WAYLAND_DISPLAY>-awww-daemon.sock`; never isolate `XDG_RUNTIME_DIR`).
- Hides SSH/GnuPG/SOPS/keyring/`/run/secrets*` paths (write confinement + narrow secret hiding, not full home isolation).
- For isolated previews, use a uniquely named transient unit with disposable cache/runtime dirs outside `/tmp`/`/var/tmp` (`PrivateTmp` hides them), absolute `WAYLAND_DISPLAY`, and follow [quickshell.md#preview-isolation](quickshell.md#preview-isolation).
