# Hyprland Lua, night-light and screenshots

[Hyprland guidance](../../hosts/nix/dotfiles/ricing/hypr/AGENTS.md) · [NixOS host guide](../nix.md)

Source ownership paths below are repository-relative.

## Source and live configuration

`hosts/nix/dotfiles/ricing/hypr/hyprland.lua` loads the modules in `hosts/nix/dotfiles/ricing/hypr/hyprland/`. `hosts/nix/modules/home/quickshell.nix` maps the whole source directory to the user's runtime `~/.config/hypr` through an out-of-store symlink. Source edits need no rebuild. `hyprctl reload` applies them, but is not validation. Verify that the live symlink points at this source before relying on reload.

This is the Lua API (Hyprland ≥0.55), not deprecated hyprlang. `hosts/nix/dotfiles/ricing/hypr/current_scheme.lua` reads `scheme.current`. It falls back to `scheme.default` if loading fails, the result is not a table, or `primary` is absent. It does not validate the remaining roles before `hosts/nix/dotfiles/ricing/hypr/variables.lua` interpolates them. A failed import can silently truncate configuration, losing keybinds and window rules. Matugen owns the writable generated `hosts/nix/dotfiles/ricing/hypr/scheme/current.lua`. Do not deploy a store symlink there.

The entry point creates `hypr-vars.lua` and `hypr-user.lua` on first start and loads these optional overrides from runtime `~/.config/hypr-user/`. Keep them distinct from tracked sources. Shared shell/Neovim settings belong to [common guidance](../../common/AGENTS.md).

`io.open(…, "w")` cannot create a missing directory. Preserve `maybe_create`'s `mkdir -p` before the Lua `require`. Without it, a raw Lua error aborts subsequent configuration without a log line.

`env.lua` retains `ELECTRON_OZONE_PLATFORM_HINT=auto` for older bundled Electron
runtimes. [Electron 38 removed it and defaults to Wayland in Wayland sessions](https://www.electronjs.org/docs/latest/breaking-changes#removed-electron_ozone_platform_hint-environment-variable).
Nixpkgs' current Electron version does not establish the version bundled by
every application, including Discord. Remove the hint only after checking all
retained bundled runtimes and their Wayland launch behavior.

UWSM already exports `XDG_CURRENT_DESKTOP`, `XDG_SESSION_DESKTOP` and `XDG_SESSION_TYPE=wayland`,
so `env.lua` does not repeat them. It keeps two fallbacks: Qt 5 replaces its default with
`wayland` alone in a Wayland session, so `QT_QPA_PLATFORM=wayland;xcb` lets Qt 5 apps without the
Wayland plugin use XWayland. SDL fails when no listed driver exists, and Proton passes the Linux
environment to Windows games, so `SDL_VIDEODRIVER` keeps `windows` for their SDL builds.

## Lua and monitor pitfalls

A raw Lua error aborts the rest of a file without a log line. Bad `hl.*` arguments log and continue. `--verify-config` is the reliable parser check. `hyprctl configerrors` can be empty even after a broken reload.

- Window/layer rules use **RE2**, not Lua patterns. Escape as `\(` and `\.`, never `%(` or `%.`. `%` is not an RE2 metacharacter, so `%.` matches a literal `%` and the rule silently misses.
- Monitor rules use `desc:` from `hyprctl monitors`, without the trailing port name, not a connector name. An unmatched rule is not an error: the fallback `output = ""` rule takes over at the preferred mode. `mode = "highrr"` sorts refresh before resolution and is wrong as a blanket fallback.
- `hyprctl dispatch` takes Lua as of 0.56. Legacy `hyprctl dispatch closewindow address:0x…` is a syntax error. Lua form: `hyprctl repl 'hl.dispatch(hl.dsp.window.close({ window = "address:0x…" }))'`. This closes a window. Use only an intended disposable target.

Since [Hyprland 0.57](https://github.com/hyprwm/Hyprland/releases/tag/v0.57.0),
the Lua spring coefficient in `hyprland/animations.lua` is `damping`. Convert
Material's damping ratio with `2 * dampingRatio * sqrt(stiffness * mass)`.
Native springs settle physically; Bézier speeds are in 100 ms units.

The special-workspace opacity rule in `hyprland/rules.lua` dims overlays
over fullscreen windows. Spotify and Discord (including the Discord web
app) are exempt so their windows stay opaque over games.

`hyprland/rules.lua` quirks:

- The screen-share picker (`hyprland-share-picker`) floats only after mapping, too late for the generic float rule, and master layouts would then place it at 0,0; its own rule floats, sizes and centers it.
- Waydroid per-app windows have class `waydroid.<package>`; the full UI is `Waydroid`.
- Hyprland reverses slide direction on exit, so a `top` slide sends a drawer back down.
- Close and move events can precede the window's final state, and closing windows are still mapped during the event. Workspace follow-up logic coalesces and rechecks after close/move and focus settle. Move events expose only the destination, so it retains each window's previous workspace ID.

The [Waydroid pinch overlay](../nix.md#desktop-service-policy) in
`hosts/nix/pkgs/waydroid-pinch/main.c` binds `wl_compositor` up to version 4 and
uses `wl_surface.damage_buffer` where available. Older compositor versions
receive surface-coordinate damage. The overlay uses unscaled buffers sized to
the surface, so both paths invalidate the same area.

## Tearing and direct scanout

`hosts/nix/dotfiles/ricing/hypr/hyprland/general.lua` disables
`general.allow_tearing` globally. This is independent of the TCL's
fullscreen-only VRR policy.

`hyprctl monitors` names unmet conditions, for example:

```text
tearingBlockedBy: next frame is not torn,user settings,window settings
solitaryBlockedBy: windowed mode,special workspace,missing candidate
```

`user settings` is the `allow_tearing` gate. `window settings` is the rule. **`next frame is not torn` is per-frame state, not a configuration failure.** Read this with the game fullscreen and focused. `activelyTearing` shows whether tearing is active. `missing candidate` means no qualifying window, as with an open special workspace.

`render:direct_scanout` is separate and stays `0` in
`hosts/nix/dotfiles/ricing/hypr/hyprland/misc.lua`. Mode `2` with osu!lazer
tagged `content = "game"` coincided with two 4-second freezes on NVIDIA
615.78.08, each logged as `nvidia-drm` `Flip event timeout on head 0`.
`directScanoutBlockedBy` uses `user settings` to refer to this mode setting.

## Night-light service and IPC

`hosts/nix/modules/system/session.nix` uses the user unit shipped by `hyprsunset`: `systemd.packages` plus explicit `wantedBy`. NixOS does not act on the packaged unit's `[Install]`. The configuration deliberately excludes the daemon from `environment.systemPackages`. Control it through `hyprctl hyprsunset`. A manually started second daemon fails with `A CTM manager is already running on the current compositor.`

The schedule is `hosts/nix/dotfiles/ricing/hypr/hyprsunset.conf`, reached through the live directory symlink. The 21:00 profile warms to 4000K. The 07:00 profile restores identity. Schedule edits need no rebuild. Do not use Home Manager's `services.hyprsunset` here. It writes a file inside the directory that Home Manager already maps whole.

Counterintuitive daemon semantics to preserve:

- The daemon does not implement the `--config` flag advertised by `--help`. Passing it exits with `Argument not recognized` naming the path. Do not assume that an alternate config can be tested through that flag.
- Startup selects by wall clock, not only at a schedule boundary. `Loaded N profiles` confirms parsing. `Invalid time format` skips only the malformed block. A mid-evening session starts warm.
- Config `gamma` is a multiplier. IPC `gamma` is a percentage. The default is respectively `1` and `100`. Sending `0.8` over IPC is almost black, not modest dimming.
- Bare `temperature` and `gamma` are getters. Bare `identity` is a setter. `reset` alone rereads the schedule and applies the current profile. `reset temperature`/`reset gamma` reset only that axis to its default.
- `profile` reports the scheduled block's fields, not current override state. There is no live getter for identity.
- A temperature request clears identity itself: from `identity true`, `temperature 4000` applies 4000K without a preliminary call.
- Connect failure is written to stdout, not stderr, and exits 3. Validate temperature readings as digits. Redirecting stderr does not remove the error sentence.

The Quickshell `night-light` view offers schedule, off and three warmth levels, each as one request. Its desktop entry is searchable by name or `sunp`. Treat anything other than `ok` as failure and leave the failure visible. An invalid request can reply `invalid command` yet exit 0. Never trust only the exit status.

## Screenshots

`hosts/nix/home.nix` installs `hyprshot`. Bindings and the explicit output directory are in `hosts/nix/dotfiles/ricing/hypr/hyprland/keybinds.lua`. The package injects `grim`, `slurp`, `jq` and `wl-clipboard` into its own PATH. The wrapper needs no extra user-facing packages.

- `-m output` alone invokes slurp to select a monitor and blocks until a click. Even on one monitor it is not an immediate fullscreen grab. `active` is a modifier, not a mode: keep `-m output -m active` for Print.
- Pass `-o` explicitly. Hyprshot's default starts with `SAVEDIR=${XDG_PICTURES_DIR:=~}` and relies on `xdg-user-dir` for fallback resolution when the variable is unset. Do not tie screenshot success to the user's incidental environment.

## Parser and reload failure modes

Follow [Quickshell preview isolation](quickshell.md#preview-isolation) before starting a nested compositor.

- `hyprctl reload` does not append to `hyprland.log`. “No new errors” proves nothing. The log grows at startup, not reload.
- `hyprctl configerrors` reflects startup parsing and can stay empty after a broken reload, including `hl.env("XCURSOR_SIZE", nil)`.
- `pcall` cannot catch `hl.*` argument errors: the native error collector receives them instead of Lua exceptions. `pcall(hl.env, k, v)` can return true for a rejected value. Do not type-check native calls through the REPL.
- `hl.env`'s “must be a string” can mean the value was `nil`, not numeric. `CLuaConfigString::parse` uses `lua_isstring`, which also accepts numbers.
- A wrong `desc:` silently misses and uses the fallback. Do not change the live monitor as an incidental diagnostic step.

`hyprctl binds -j` exposes truncated keybind loading. `hyprctl getoption <opt>` reports values after a suspected abort.
`hyprctl repl 'return require("variables").x'` reads a real config value.
