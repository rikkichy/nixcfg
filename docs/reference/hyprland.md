# Hyprland Reference

Sources: `hosts/nix/dotfiles/ricing/hypr/`, `hosts/nix/modules/home/quickshell.nix`, `hosts/nix/modules/system/session.nix`, `hosts/nix/home.nix`.

## Live config and Lua 0.55+ pitfalls

- `quickshell.nix` maps `~/.config/hypr` to `hosts/nix/dotfiles/ricing/hypr/` via `mkOutOfStoreSymlink` (no rebuild for Lua edits; `hyprctl reload` applies). `hyprland.lua` creates/loads optional `~/.config/hypr-user/{hypr-vars,hypr-user}.lua` — keep `maybe_create`'s `mkdir -p` before `io.open(..., "w")` or a raw Lua error silently aborts remaining config.
- `current_scheme.lua` loads Matugen-owned `scheme/current.lua` (never store-symlinked) and falls back to `scheme/default.lua` if missing/non-table/`primary` absent.
- `env.lua` keeps `ELECTRON_OZONE_PLATFORM_HINT=auto` (for older bundled Electron apps such as Discord), `QT_QPA_PLATFORM=wayland;xcb` (Qt 5 XWayland fallback), and `SDL_VIDEODRIVER` including `windows` (Proton passes Linux env to Windows SDL builds). UWSM exports `XDG_CURRENT_DESKTOP`/`XDG_SESSION_DESKTOP`/`XDG_SESSION_TYPE=wayland`.
- **Silent failure traps**:
  - Raw Lua errors abort the rest of a file with no log line; bad `hl.*` args log and continue. `pcall` cannot catch native `hl.*` errors; `hyprctl reload` does not append to `hyprland.log`; `hyprctl configerrors` reflects startup only. Use `--verify-config`, `hyprctl binds -j`, `hyprctl getoption <opt>`, and `hyprctl repl 'return require("variables").x'`.
  - `hl.env` "must be a string" often means `nil`, not numeric (`lua_isstring` accepts numbers).
  - Window/layer rules use **RE2**, not Lua patterns (`\(` and `\.`, never `%(` or `%.`).
  - Monitor rules use `desc:` from `hyprctl monitors` without trailing port name; unmatched rules silently fall back to `output = ""`. Never use `mode = "highrr"` as a blanket fallback (sorts refresh before resolution).
  - `hyprctl dispatch` takes Lua since 0.56: `hyprctl repl 'hl.dispatch(hl.dsp.window.close({ window = "address:0x…" }))'`.
  - Since 0.57, spring coefficient in `animations.lua` is `damping = 2 * dampingRatio * sqrt(stiffness * mass)`; Bézier speeds are in 100 ms units.
  - `rules.lua` quirks: `hyprland-share-picker` maps before floating (needs its own float/size/center rule); Waydroid windows are `Waydroid` or `waydroid.<package>`; Hyprland reverses slide direction on exit; close/move events precede final window state and move events expose only destination (coalesce and track previous workspace ID). Spotify and Discord (including web) are exempt from fullscreen special-workspace dimming.

## Tearing, direct scanout, and screencopy

- `general.lua` disables `allow_tearing`; `misc.lua` sets `vrr = 0` and `render:direct_scanout = 0` (mode `2` caused 4 s `nvidia-drm` `Flip event timeout on head 0` freezes in osu!lazer).
- In `hyprctl monitors`, `tearingBlockedBy: next frame is not torn` is normal per-frame state, not misconfiguration.
- `xdph.conf` caps `screencopy.max_fps = 60` alongside `allow_token_by_default = true` so `xdg-desktop-portal-hyprland` does not exhaust PipeWire buffers (`Out of buffers` retry loops) when capturing the 280 Hz panel.

## `hyprsunset` (`session.nix`, `hyprsunset.conf`)

- Runs via packaged user unit (`systemd.packages` + `wantedBy = [ "graphical-session.target" ]`), excluded from `environment.systemPackages` (control via `hyprctl hyprsunset`; do not enable Home Manager `services.hyprsunset`, which conflicts with the symlinked `~/.config/hypr` directory).
- Daemon quirks: `--config` fails with `Argument not recognized` despite `--help`; startup selects schedule by wall clock (21:00 → 4000K, 07:00 → identity); config `gamma` is a multiplier (`1`) while IPC `gamma` is a percentage (`100` — sending `0.8` blacks out the screen); bare `identity` is a setter with no live getter (`profile` shows scheduled block, not override); `temperature` clears identity automatically; connect failure prints to stdout and exits 3; invalid IPC replies `invalid command` with exit 0 (require exact `ok`).

## `hyprshot` (`hosts/nix/home.nix`, `keybinds.lua`)

- Wrapper bundles `grim`, `slurp`, `jq`, `wl-clipboard`.
- Keep `-m output -m active` for immediate fullscreen Print (`-m output` alone blocks on slurp; `active` is a modifier, not a mode) and pass `-o` explicitly (otherwise falls back to `XDG_PICTURES_DIR`).
