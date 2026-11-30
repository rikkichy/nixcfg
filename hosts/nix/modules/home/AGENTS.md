# Linux desktop Home Manager

Modules own host `nix` integrations, not Darwin or shared shell/Zed policy.
Source ownership paths below repository-relative.
[desktop runbook](../../../../docs/nix.md) owns operator actions; use
[common guidance](../../../../common/AGENTS.md) for portable policy.

## Application state and diagnosis

- `applications.nix` owns browser MIME defaults, Thunar integration, absent-only
  osu! + Audacity seeds. Preserve writable app-owned settings: never force into store
  symlinks or overwrite existing seeds. Keep credentials, account data, osu!
  database-specific IDs out of seeds; do not seed `framework.ini` or `client.realm`.
  See [osu!](../../../../docs/reference/osu.md).
- Thunar bookmarks intentionally declarative GTK store links; declared xfconf
  values reapply at activation, undeclared values stay app-owned.
  Preserve tumbler/xfconf integration. Diagnose portal activation stall by
  comparing direct startup, D-Bus activation, user journal, not last
  terminal message. See [file manager](../../../../docs/reference/file-manager.md).
- Observe real running window class before changing `StartupWMClass`;
  launcher `Icon=` resolution = separate path. Single-instance handoff is not
  proof launch failed. Browser previews use disposable profiles, never
  live profile; headless rendering proves neither Wayland acceleration nor
  DRM playback. See [browser](../../../../docs/reference/browser.md).
- Prefer official tools/native launchers + existing Nix integration over
  wrapper scripts or project-specific PATH changes. Package inventory → system
  modules; package wiring → `hosts/nix/pkgs/overlay.nix`.
  Flatpak visibility ≠ host visibility; OpenDeck keys execute on host
  and require host action's approval. Profiles stay GUI-owned/absent-only.
  See [packages](../../../../docs/reference/packages.md) and [OpenDeck](../../../../docs/reference/opendeck.md).

## Shell and launcher deployment

- `quickshell.nix` owns service, helper environment, QML deployment;
  `desktop-tools.nix` owns desktop entries. Read [Quickshell](../../../../docs/reference/quickshell.md)
  and [launchers](../../../../docs/reference/launchers.md) before changing them.
- QML store-deployed with service restart trigger; Hyprland = live
  out-of-store directory symlink. Generated Quickshell colors + Hyprland
  scheme stay writable. Do not confuse source edit with deployment/restart.
- Use native Quickshell service models/Qt controls; inspect pinned `.qmltypes`
  before assuming APIs. Guard disposable objects' null/readiness states. Keep
  keyboard navigation, accessible action names, keyboard-only focus, reduced
  motion. Pass external values as argv, never interpolate into shell code.
- Preserve GIO launch bridge, exact desktop/action membership checks, Foot
  XDG terminal preference, explicit service environment. Do not change
  session's desktop identity to expose tools-only entries.
- Never replace live notification daemon or mutate audio/network state for
  candidate testing. Previews require separate compositor + D-Bus session;
  snapshot and restore user-manager and D-Bus activation environments around
  nested Hyprland. Follow isolation procedure in Quickshell reference.

## Theme and service lifecycle

- `matugen.nix` owns Linux palette destinations, `wpp`/`awpp`, wallpaper
  services; `foot.nix` consumes terminal sequences. Read
  [wallpapers](../../../../docs/reference/wallpapers.md) and
  [palettes](../../../../docs/reference/palettes.md). Edit templates, not generated
  output; keep terminal ANSI hues distinct; inspect both hosts for shared
  template changes. Darwin has own lifecycle, not Linux services/OSC delivery.
- Display selected wallpaper/start animation before palette work. Preserve
  failure ordering + success-record semantics; failed service stops must not
  erase animated record. Critical steps stay outside Matugen hooks, whose
  failures can report success. Keep `source_color_index = 0` for unattended use
  and separate GTK3/GTK4 outputs; pinned multi-output form loses earlier paths.
- awww readiness requires bounded successful query, not merely started process;
  restoration regenerates palettes. Sandbox only awww: preserve `PrivateUsers`,
  filesystem protections, writable cache/runtime-parent access. Do not apply
  that sandbox to theme generation, restoration or mpvpaper; animation stays on
  bottom layer. Static cursor assets stay immutable/Home Manager-owned.
- Preserve each service's actual owner: Quickshell/wallpaper follow graphical
  session. OpenDeck's once-per-session
  launch + timer-driven Flatpak bootstrap belong to system modules, not delayed
  compositor commands. Use [startup](../../../../docs/nix.md#session-application-startup)
  and [audio](../../../../docs/nix.md#desktop-audio) runbooks for
  diagnostics and separately approved runtime acceptance. Evaluation or process
  startup alone does not prove GUI, audio, IPC or sandbox behavior.
