# Hyprland live configuration

Read [Lua, night-light and screenshot reference](../../../../../docs/reference/hyprland.md) before changing this tree. Source ownership paths below repository-relative.

- `hosts/nix/modules/home/quickshell.nix` maps whole directory to runtime `~/.config/hypr` via out-of-store symlink. Source edits can affect live session without rebuild. Verify link target before relying on reload; reload = application action, not validation.
- Hyprland's Lua API (≥0.55), not legacy hyprlang. Keep `current_scheme.lua`'s palette-shape validation + `scheme.default` fallback. Matugen owns writable `scheme/current.lua`; never replace with store symlink. Preserve `maybe_create`'s directory creation before `require`; keep optional runtime `~/.config/hypr-user/` overrides separate from tracked sources.
- Raw Lua errors can silently abort all subsequent config. When parser verification authorized, use `--verify-config`; empty `hyprctl configerrors` or unchanged reload log does not prove success. Native `hl.*` argument errors do not become `pcall` exceptions. Check loaded binds/options for truncation, not trust reload alone.
- Window/layer rules = RE2, not Lua patterns. Monitor rules match `desc:` without trailing port name; unmatched rule silently uses fallback. Do not alter live monitor as incidental diagnostic. Lua dispatcher syntax required; close only intended disposable windows.
- Keep `ELECTRON_OZONE_PLATFORM_HINT=auto` until every retained bundled Electron runtime + its Wayland launch behavior checked; Nixpkgs' Electron version alone is not evidence.
- Tearing requires `general.allow_tearing`, window's `immediate` rule, solitary fullscreen/focused candidate. Per-frame `next frame is not torn` is not config failure; direct scanout separate.
- `hosts/nix/modules/system/session.nix` owns packaged hyprsunset user service. Do not add Home Manager's service inside this already whole-mapped directory or start second daemon. Its advertised `--config` flag unsupported. IPC gamma = percentage, config gamma = multiplier; bare `identity` mutates state. Command requires `ok`, not merely exit zero. Consult reference before IPC changes.
- Screenshot bindings retain explicit `-o` and Print's `-m output -m active`; `-m output` alone blocks for monitor selection. hyprshot wrapper already supplies its tools.
- Nested compositor/cursor previews must follow [isolated session and activation-environment restoration](../../../../../docs/reference/quickshell.md#preview-isolation). Private bus alone does not protect real user-manager environment.
