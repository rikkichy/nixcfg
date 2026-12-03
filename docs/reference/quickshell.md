# Quickshell — native UI and preview isolation

[Quickshell guidance](../../hosts/nix/dotfiles/ricing/quickshell/AGENTS.md) · [Host shell guide](../nix.md#expressive-desktop-shell)

Source ownership paths below are repository-relative.

## Ownership and API boundaries

`hosts/nix/modules/home/quickshell.nix` owns the user service, QML deployment and
live Hyprland symlink. `hosts/nix/dotfiles/ricing/quickshell/` owns the Material 3
Expressive UI. Home Manager deploys the runtime files and bundled licenses and
uses the same store path in `Unit.X-Restart-Triggers`. Contributor guidance is
not deployed. The GIO helper is packaged separately on the service's PATH.
Both service and CLI select `expressive`.
The service's Qt scale applies to shell geometry and text only. Shell-spawned
commands drop the Qt scale override while keeping the rest of the environment.

Quickshell is a toolkit, not a preconfigured desktop. `ShellRoot` owns singleton services and IPC. `Variants` creates a `PanelWindow` per screen. Use native `Quickshell.Hyprland`, `Services.Pipewire`, `Services.Mpris`, `Services.SystemTray`, `Services.Notifications`, `Networking` and `Bluetooth` models. Read the pinned package's `.qmltypes` or matching upstream tag rather than relying on older API examples.

Hyprland delivers the launcher, Settings, Sound, VPN and emoji shortcuts to the running shell through `GlobalShortcut`. The launcher and Settings trigger on release. The native shortcuts and the `desktop` IPC `toggle` method share the same panel selection logic. IPC also exposes `wallpaper`, `close`, `dismissAll`, `dnd`, `hide`, `reveal` and `status`.

```sh
quickshell -c expressive ipc call desktop toggle sound
quickshell -c expressive ipc call desktop status
```

Do not name an IPC method `show`: the CLI consumes it as its own subcommand. IPC arguments are typed. External actions use argv arrays. Never interpolate window titles, SSIDs or device names into shell commands.

## Native service lifetimes

- `workspace.activate()` understands Lua Hyprland. `Hyprland.dispatch()` does not translate legacy dispatcher strings. This host expects `hl.dsp.*`.
- Occupied workspaces appear beneath the centered rail clock. Filter native `workspace.toplevels.values`, not a fixed range or just the focused workspace. `monitor.activeWorkspace` describes ordinary workspaces. Special selection reads `lastIpcObject.specialWorkspace`. One root raw-event handler refreshes monitors on `activespecial`/`activespecialv2`. Active specials take precedence for the highlight. Special icons follow names, not temporary IDs.
- Workspace, monitor, audio and service objects can disappear. Guard null pointers. Never cache deleted native objects in persistent JS state.
- `PwObjectTracker` binds selected audio nodes. Wait for `node.ready` before audio reads/writes. Device selection writes `preferredDefaultAudioSink` or `preferredDefaultAudioSource`. Volume is a fraction, not a percentage.
- NetworkManager support is native. The Internet panel submits WPA/WPA2-Personal and WPA3-SAE credentials through `WifiNetwork.connectWithPsk`; NetworkManager owns profile storage. The masked field clears on submission or dismissal. Other credential types use **Network settings** (`nmtui`). Bluetooth pairing/details use Blueman. Network and Bluetooth rows are built for the presented section and kept when that section closes. Scan control and failure observers live independently of the visual rows, so switching sections does not discard an outstanding connection error. Do not add a second secrets agent or show silent success for asynchronous requests.
- Tray activation, secondary activation and scrolling use the native item. `TrayMenu.qml` opens DBus menu models through `QsMenuOpener` and renders Qt Quick `Menu` windows, including submenus, separators and checked actions. Use `Popup.Window`, not platform menus or rail-clipped `Popup.Item`. Loaders own menu entries: detach with `takeItem`/`takeMenu`, never destructive `removeItem`/`removeMenu`. Release opener models after close-event dispatch.
- Notifications require `tracked = true` during delivery. A `RetainableLock` holds expired history and image data. Closing releases the entry. Actions are disabled after expiry. D-Bus timeouts are milliseconds despite the misleading upstream header comment. Critical/zero-timeout notifications remain until explicitly closed. Identical replacement payloads emit no update signal, so this API cannot restart their timer.

## Surface geometry, focus and motion

Rail windows reserve 80 Qt logical pixels, scaled with the shell. Popovers are compact overlay-layer windows with top/left anchors, not full-screen surfaces. Click handlers pass their actual button. Keyboard IPC resolves the matching button on the focused monitor. Source geometry determines the anchor, and the shell submits the popover at final, content-sized, screen-clamped bounds.

Hyprland alone animates `expressive-panel` with `popin 96%` and the configured layer fade. Do not add QML surface resizing, transform springs or first-frame gates. `QS_REDUCED_MOTION=1` selects `expressive-panel-static`, whose layer rule disables compositor animation. Keep presented content when hiding so the compositor's closing snapshot does not change contents.

Popovers use on-demand layer keyboard focus and a `HyprlandFocusGrab` limited to the mapped popover. Outside clicks dismiss it, including empty rail space. Escape also closes it. Exclusive layer focus redirects outside pointer input into the popup and prevents the grab from clearing. Popover/OSD windows reserve no space. Fullscreen behavior remains compositor-owned.

The launcher, rail popovers and menus use borderless fills. Menu fills contrast with the surrounding panel.

Use Qt Controls' `visualFocus`, not `activeFocus`, for outlines. Mouse clicks retain active focus after the pointer leaves but must not leave keyboard rings. Keep `Qt.StrongFocus` and Tab/Backtab navigation, accessible action labels and reduced-motion behavior. Native controls use the Basic style so custom backgrounds are supported.

`Launcher.qml` is a separate centered, screen-bounded panel shared by app, desktop-tool and utility modes, using the same compositor animation and focus-grab policy. It is mutually exclusive with the rail popovers. A popover's cleared grab dismisses only that popover, never a newly opened launcher. The grid uses native `GridView` navigation; the search `TextField` uses `focusReason` for keyboard-only rings because it has no `visualFocus` property. QML's JavaScript engine lacks `flatMap` and object spread; use supported array operations for metadata snapshots. GIO visibility and launch semantics live in `desktop-apps.py`; see [Launchers](launchers.md). `UtilityPicker.qml` supplies native VPN, night-light, power and emoji models to the same grid.

Each search collects matching entries before sorting, then rebuilds the grid's visible tiles. Each tile loads only its gallery preview, emoji glyph or icon artwork. The app launcher and utility picker icons tint and clip in one `MultiEffect` layer with a shared circular mask. A tonal circle backdrop sits behind it, and a slight zoom lets rounded-square theme icons fill the circle like full-bleed app art. The grid keeps a plain array model because score ordering moves rows, and diffing moves through `ScriptModel` crashes Quickshell 0.3.2's delegate model. Order-preserving lists (rail workspaces, notification popups and history) use identity-compared `ScriptModel`s so existing delegates and decoded images survive updates.

## Shared component contracts

- Device buttons open separate microphone, sound/media, networking and Bluetooth contents. Left-click microphone opens controls. Right-click microphone or sound toggles mute. Keep clocks/personalization out of device popovers and DND in notification history.
- **Audio header and switch.** The shared dropdown sits beside a native Qt `Switch` above the slider. With fewer than two devices, selection remains visible but disabled. On means unmuted. Shared switches track the pointer while dragging and animate to the confirmed device state when released. Derive position from fixed geometry, never animated width.
- **`ExpressiveSlider.qml`.** Shares horizontal/vertical motion across Sound, Microphone and volume OSD. Actual audio changes immediately. The display animates. A passive `PointHandler` uses Qt's axial drag threshold to separate jitter from dragging, which follows directly. Click release must not finish the animation. One native `NumberAnimation` retargets from displayed position while bound `targetPosition` observes settled native state. Keep handle geometry fixed and tracks tied to displayed position. Hiding or disabling motion stops and synchronizes immediately. Keep this handling here, not in callers.
- **`ExpressiveComboBox.qml` / `MenuStyle.qml`.** Reuse native selection, keyboard-only focus rings, long-name elision and bounded scrolling/dismissal. Reduced motion disables transitions. Device options use `Popup.Item` within the layer surface/focus grab. Tray menus require `Popup.Window`. Shared row/surface rendering belongs in `MenuStyle.qml`.
- **`BoxIcon.qml` / `PlaybackButton`.** Use bundled, palette-tinted SVGs, never font glyphs or desktop-theme arrows. Tinting samples a hidden, stretched `Image` directly through `MultiEffect`, avoiding a per-icon offscreen layer. Playback reuses `ExpressiveButton` input/accessibility and native MPRIS capability gates. Missing/loading/failed or widescreen artwork uses `music-library-filled`. Narrower artwork preserves aspect ratio. App-provided tray/menu/notification icons remain external. Component sources own exact visual tokens.
- **Rail glyphs.** `Bar.qml` draws the existing filled Boxicons paths with Qt Quick's curve renderer so fractional shell scaling does not resample small glyph textures. The rail assets use untransformed paths in a 24×24 view box. App-provided tray artwork stays on its existing image path.
- **Notification history.** Preserve the DND action's 48px target and accessible action label. Native `ListView`/`ScrollView` cards are recycled: retained state belongs in `NotificationCenter`, and actions follow the current entry. Content height is capped. Keep a nonzero initial viewport for short histories. App icons/body images load asynchronously with bounded source sizes.

## Palette and native crash boundary

`Theme.qml` uses `FileView` to read the writable runtime `quickshell/colors.json` under the user's config directory. It explicitly reloads on changes and preserves the last valid palette. Never deploy it as a store symlink. Matugen ownership is in `hosts/nix/modules/home/matugen.nix`. Follow [palette contracts](palettes.md) for palette changes.

A changed palette blends every role from the colors currently on screen over 220 ms, so consumers need no per-component colour animation. Transition endpoints are parsed once; an interrupted morph still takes its starting colors through the same hex representation. Existing `Behavior on color` blocks must stay disabled while `Theme.morphing`; per-frame retargeting otherwise restarts them every frame and holds the old colour until the morph ends. At the same time every `ExpressiveButton` shares one inverted `Theme.popScale` bounce: a 90 ms squeeze to 0.88, then an elastic release past rest. It is a `Scale` transform, separate from the press spring on `scale`. The first load, identical reloads and `QS_REDUCED_MOTION=1` apply instantly without a pop.

Colour properties use `textOn*`, avoiding QML's `on*` handler-name interpretation. Icon-only buttons use a centered `BoxIcon` content item and an accessible description. `AbstractButton.icon` is a final native property. Font family is `Google Sans Flex`. Emphasized text uses `Bold Rounded`, not `Rounded` plus a weight that the named style overrides.

The active package is unmodified Nixpkgs Quickshell for binary-cache reuse.
Deleting `requestSocket` during `readyRead` can let Qt access its freed sender
during `channelReadyRead`, so the stock package retains that crash risk.
Re-enable this workaround in `hosts/nix/pkgs/overlay.nix` if Hyprland IPC
crashes Quickshell, accepting a local Quickshell build:

```nix
quickshell = prev.quickshell.overrideAttrs (old: {
  postPatch = (old.postPatch or "") + ''
    substituteInPlace src/wayland/hyprland/ipc/connection.cpp \
      --replace-fail 'delete requestSocket;' 'requestSocket->deleteLater();'
  '';
});
```

A Quickshell `Process` that fails to start becomes stopped without emitting
`exited`; utility commands and gallery workers treat that transition as a failure.

The fixed thumb geometry of the audio switch in `ControlCenter.qml` is adapted
from [QmlMaterial's `Switch.qml`](https://github.com/hypengw/QmlMaterial/blob/main/qml/control/Switch.qml)
under the MIT License; see `hosts/nix/dotfiles/ricing/quickshell/LICENSE.QmlMaterial`.

## Preview isolation

Only one notification daemon can own the session bus. Candidate shells require a separate compositor **and** D-Bus session.
Never displace the running desktop or change live audio/network state during a preview.
The [host guide](../nix.md#expressive-desktop-shell) records the design rationale.

Nested Hyprland can modify the real user-manager and D-Bus activation environment even when Quickshell uses a private bus. Before a preview, snapshot live `WAYLAND_DISPLAY`, `DISPLAY`, `HYPRLAND_INSTANCE_SIGNATURE` and compositor/cursor variables, including whether each was unset. Restore both activation environments afterward, including on failure. Check the user-manager display against `hyprctl instances` before starting real services. A deleted preview socket makes awww and Quickshell fail to start and leaves Home Manager waiting for wallpaper readiness.
