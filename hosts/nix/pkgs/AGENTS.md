# Linux desktop packages

Subtree owns Linux-only packages for host `nix`. Source ownership paths
below repository-relative. Read [desktop runbook](../../../docs/nix.md)
before consequential operations; [package details](../../../docs/reference/packages.md)
cover AppImages, Filen, Telegram proxy.

## Ownership and package boundaries

- `hosts/nix/pkgs/overlay.nix` wires `ricing/`, `bypasses/`, `waydroid-pinch/` packages.
  Inventory/services belong to `hosts/nix/modules/system/applications.nix`;
  desktop entries to `hosts/nix/modules/home/desktop-tools.nix`.
  Never import this overlay into Darwin or move Linux runtime policy into `common/`.
- Prefer official packages/tools + native launchers. Filen uses pinned upstream release binaries.
  For `appimageTools.wrapType2`, reuse `finalAttrs.contents` in
  `extraInstallCommands`; never extract the same image twice.
- Quickshell stays unpatched for stock binary-cache reuse. Its disabled
  socket-lifetime workaround lives in
  [Quickshell crash boundary](../../../docs/reference/quickshell.md#palette-and-native-crash-boundary);
  read it before patching Quickshell.
- `common/pkgs/tg-ws-proxy.nix` (shared with `ne`) packages headless server, not tray UI or updater.
  Proxy routing/security belongs to [networking runbook](../../../docs/nix-networking.md),
  not application-side bypass. External projects own their toolchains;
  shared Zed/toolchains belong to [common guidance](../../../common/AGENTS.md).
- `ricing/` owns static font/icon assets; generated palettes stay writable.
  Use [palette](../../../docs/reference/palettes.md) reference for format/font contracts.

## Runtime and external ownership

- Native VTube Studio OpenDeck plugin, inspector, tests + static Linux
  packaging belong to [rikkichy/vts-opendeck](https://github.com/rikkichy/vts-opendeck).
  This checkout only pins + exposes its package; never develop or migrate
  plugin/profile state here. Follow [plugin runbook](../../../docs/nix.md#opendeck-vtube-studio-native).
- Flatpak-visible `/nix/store` ≠ host store. Native sandbox plugins
  must be static or carry their runtime. OpenDeck Run Command already invokes
  host via `flatpak-spawn --host`/`distrobox-host-exec`; testing it needs
  same approval as host action. Read [OpenDeck](../../../docs/reference/opendeck.md)
  before changing permissions or diagnosing missing sockets.
