# Linux desktop packages (`nix`)

Linux-only packages for host `nix`. Reference: [docs/nix.md](../../../docs/nix.md).

- `overlay.nix` wires `ricing/`, `waydroid-pinch/`, `strata.nix`, `openbot.nix`, `discord-phoenix.nix`, `nokochat.nix`, `vpn`, `tg-ws-proxy`. Inventory/services belong in `modules/system/applications.nix`; never import this overlay on Darwin.
- For `appimageTools.wrapType2`, use `finalAttrs.contents` in `extraInstallCommands` (never extract twice).
- Keep Quickshell unpatched for cache reuse ([quickshell crash boundary](../../../docs/reference/quickshell.md#native-crash-workaround-inactive)).
- `ricing/` owns static font/icon assets; generated palettes stay writable ([palettes reference](../../../docs/reference/palettes.md)).
- Flatpak mounts its own `/nix/store` ([opendeck reference](../../../docs/reference/opendeck.md)).
