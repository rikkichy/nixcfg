# Quickshell and Launcher Reference

Sources: `hosts/nix/dotfiles/ricing/quickshell/`, `hosts/nix/modules/home/{quickshell,desktop-tools}.nix`, `hosts/nix/pkgs/ricing/mignon-icon-theme.nix`.

## Deployment, IPC, and API boundaries

- `quickshell.nix` deploys QML + bundled licenses to the Nix store with the same store path in `Unit.X-Restart-Triggers`, runs config `expressive` at 120% Qt scale (shell-spawned commands strip Qt scale override), and puts `desktop-apps.py` + `foot.desktop` XDG terminal on PATH.
- `GlobalShortcut` delivers launcher (bare Meta release), Settings (Meta+Alt release), Sound, VPN, and emoji shortcuts; `desktop` IPC exposes `toggle`, `wallpaper`, `close`, `dismissAll`, `dnd`, `hide`, `reveal`, `status` (never name an IPC method `show` — CLI reserves it). Always pass external args as argv arrays, never interpolated shell strings.
- Inspect pinned `.qmltypes` rather than older upstream examples:
  - `workspace.activate()` works with Lua Hyprland; `Hyprland.dispatch()` requires `hl.dsp.*`.
  - Occupied workspaces filter `workspace.toplevels.values`; special workspace selection reads `lastIpcObject.specialWorkspace` refreshed on `activespecial`/`activespecialv2` (icons keyed by name, not ID).
  - Guard null pointers on transient workspace/monitor/audio/service objects; wait for `node.ready` on `PwObjectTracker` (volume is a fraction, not percentage).
  - Tray menus (`TrayMenu.qml` + `QsMenuOpener`): use `Popup.Window` (not rail-clipped `Popup.Item`); detach loader-owned entries with `takeItem`/`takeMenu`, never `removeItem`/`removeMenu`.
  - Notifications: set `tracked = true`, hold history/images with `RetainableLock`, treat D-Bus timeouts as ms (ignoring misleading upstream header comment); identical payloads emit no update signal.
  - QML JS lacks `flatMap` and object spread. A Quickshell `Process` that fails to start becomes stopped without emitting `exited`.
  - **Quickshell 0.3.2 `ScriptModel` crash**: launcher grid must use a plain array model because score-reordering moves crash `ScriptModel`'s delegate model; keep `ScriptModel` only for order-preserving lists (workspaces, notifications).

## Focus, motion, and shared controls

- Rail reserves 64 scaled Qt logical pixels (`56 px` framed surface with `1 px` `Theme.borderSubtle` edge and `48 px` targets); workspaces sit at the top, tray/status/notifications/clock at the bottom. Control Center unifies Audio (Output, Microphone, MPRIS), Network, and Bluetooth into a tabbed popover with on-open VPN and night-light status probes. Popovers use top/left anchors, on-demand layer keyboard focus, and `HyprlandFocusGrab` (exclusive layer focus breaks outside-click dismissal).
- Hyprland alone animates `expressive-panel` (`popin 96%` + fade); `QS_REDUCED_MOTION=1` selects `expressive-panel-static`. Keep content rendered while hiding so closing snapshots don't blank.
- Use Basic style + `visualFocus` for keyboard-only focus rings (`focusReason` on `TextField`, which lacks `visualFocus`). Keep `Qt.StrongFocus`, Tab/Backtab, 48 px targets, accessible action labels, and reduced motion.
- `ExpressiveSlider.qml`: single `NumberAnimation` on displayed position + passive `PointHandler`; keep handle geometry fixed. Audio/network/Bluetooth switch thumb geometry is adapted from [QmlMaterial `Switch.qml`](https://github.com/hypengw/QmlMaterial/blob/main/qml/control/Switch.qml) (MIT, `LICENSE.QmlMaterial`).
- `Theme.qml`: `FileView` reloads writable `quickshell/colors.json` (never store-symlinked), morphing roles over 220 ms (`Behavior on color` disabled while `Theme.morphing`). Colour properties use `textOn*` (avoiding QML `on*` signal syntax); concentric radii (`8 / 12 / 20 px`) align with Hyprland `windowRounding = 20`; font families are `Google Sans Flex` (UI) and `DepartureMono Nerd Font` (`Theme.monoFamily` for clocks, percentages, latencies, and key hints).

## Launcher, GIO bridge, and desktop tools

- `desktop-apps.py` builds the GIO visibility snapshot at shell start and refreshes on desktop-entry changes (Quickshell 0.3.2 lacks full desktop visibility/exec support). Tool entries use `OnlyShowIn=X-DesktopTools;` without altering session desktop identity. Mode, exact desktop ID, and optional action ID pass as argv and are revalidated at launch.
- `Launcher.qml` provides inline mode tabs (`apps`, `tools`, `vpn`, `night-light`, `emoji`), full-color native app icons with in-session frecency sorting, dense emoji grid with footer preview, and an inline confirmation bar before executing `systemctl poweroff`/`reboot`.
- `UtilityPicker.qml` + `UtilityData.js` render VPN (`vpn select` with exact live TSV name, never regex `vpn use`) and night-light (`hyprctl hyprsunset`, requiring exit 0 + `ok`) as single-column tabular list rows with right-aligned latency/Kelvin telemetry, plus pinned Unicode emoji (`wl-copy`).
- Wallpaper gallery (`wpp`/`awpp` → `desktop wallpaper MODE DIRECTORY`): 4 bounded thumbnail workers decode visible rows before prefetch (prefetch writes files only, not Qt `Image` items, to respect Qt's LIFO loader); revision guards drop stale completions; applies serialize one at a time.
- `desktop-tools.nix` defines three held-Foot maintenance entries (`nh os switch --no-update-lock-file`, `nh os switch --update`, `nh clean all`); `terminalEntry` takes trusted Exec fragments only. `mignon-icon-theme.nix` strips broken upstream aliases to preserve icon fallback.

## Native crash workaround (inactive)

Active package uses stock cached Nixpkgs Quickshell. If Hyprland IPC crashes (`delete requestSocket` during `readyRead` → freed sender in `channelReadyRead`), re-enable in `hosts/nix/pkgs/overlay.nix`:

```nix
quickshell = prev.quickshell.overrideAttrs (old: {
  postPatch = (old.postPatch or "") + ''
    substituteInPlace src/wayland/hyprland/ipc/connection.cpp \
      --replace-fail 'delete requestSocket;' 'requestSocket->deleteLater();'
  '';
});
```

## Preview isolation

Only one notification daemon may own the session bus. Previews require a nested Hyprland compositor + private D-Bus session. Because nested Hyprland can overwrite the live user-manager and D-Bus activation environment (`WAYLAND_DISPLAY`, `DISPLAY`, `HYPRLAND_INSTANCE_SIGNATURE`, cursor vars), snapshot those variables (including unset state) outside the checkout before starting and always restore them on exit/failure.
