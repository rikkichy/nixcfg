# Quickshell UI (`nix`)

Read [docs/reference/quickshell.md](../../../../../docs/reference/quickshell.md) before modifying QML or `desktop-apps.py`.

- Inspect pinned Quickshell `.qmltypes` before assuming APIs; use native Quickshell services/Qt Basic controls rather than subprocess polling.
- Guard null/disposed native objects; wait for PipeWire `node.ready` (fractional volume); dispatch Hyprland with Lua `hl.dsp.*`; keep `ScriptModel` off the reordered launcher grid (Quickshell 0.3.2 crash).
- Pass all external inputs as argv arrays (never shell interpolation); keep GIO visibility/action rechecks, `vpn select` exact names, revision guards, and `hyprctl hyprsunset` exact `ok` checks.
- Preserve keyboard-only focus rings (`visualFocus`, `TextField` `focusReason`), Tab/Backtab, 48 px targets, accessible action labels, and `QS_REDUCED_MOTION=1` (`expressive-panel-static`). Hyprland alone animates panels; popovers use on-demand layer focus + bounded `HyprlandFocusGrab`.
- Tray menus use `Popup.Window` + `takeItem`/`takeMenu`; device menus use `Popup.Item`; notifications use `tracked = true` + `RetainableLock` + ms timeouts.
- `Theme.qml` reads writable `quickshell/colors.json`; use `textOn*` color properties, `Google Sans Flex` for UI text, and `DepartureMono Nerd Font` (`Theme.monoFamily`) for tabular telemetry, timestamps, and key hints.
- Preview only in a nested Hyprland + private D-Bus session, snapshotting and restoring activation environments on exit.
