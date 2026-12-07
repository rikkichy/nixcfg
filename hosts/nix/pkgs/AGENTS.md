# Linux desktop packages (`nix`)

Linux-only packages for host `nix`. Reference: [docs/nix.md](../../../docs/nix.md).

- `overlay.nix` wires `ricing/`, `waydroid-pinch/`, `strata.nix`, `openbot.nix`, `discord`, `vpn`, `tg-ws-proxy`. Inventory/services belong in `modules/system/applications.nix`; never import this overlay on Darwin.
- For `appimageTools.wrapType2`, use `finalAttrs.contents` in `extraInstallCommands` (never extract twice).
- Keep Quickshell unpatched for cache reuse ([quickshell crash boundary](../../../docs/reference/quickshell.md#native-crash-workaround-inactive)).
- `ricing/` owns static font/icon assets; generated palettes stay writable ([palettes reference](../../../docs/reference/palettes.md)).
- Native VTube Studio OpenDeck plugin lives upstream in `rikkichy/vts-opendeck`; this checkout only pins and exposes `vts-opendeck`. Flatpak mounts its own `/nix/store` ([opendeck reference](../../../docs/reference/opendeck.md)).
