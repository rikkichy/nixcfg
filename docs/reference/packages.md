# Linux package boundaries

Source ownership paths below are repository-relative.
`hosts/nix/modules/system/applications.nix` owns inventory;
`hosts/nix/pkgs/overlay.nix` owns package wiring. Follow the
[Linux package guidance](../../hosts/nix/pkgs/AGENTS.md) and
[desktop operator runbook](../nix.md).
Route proxy networking and security to the [networking](../nix-networking.md)
and [security](../nix-security.md) runbooks, not an application-side workaround.

Home Manager installs `xdg.desktopEntries` as packages under
`/etc/profiles/per-user/ri/share/applications`, including when `xdg.enable = false`.
Account for symlinked package directories when locating an installed entry.

## AppImage assets

`appimageTools.wrapType2` extracts the image at build time and runs the extracted
contents in an FHS environment. Its function form exposes `finalAttrs.contents`
to `extraInstallCommands`. Use that path instead of a separate
`appimageTools.extract` call.

## LocalSend

The desktop's `programs.localsend.package` supplies real library paths to the
upstream launcher. The pinned Dart hook emits literal quotes around its zlib
path, and the stock LocalSend argument leaves `$out` unexpanded for the bundled
Rust library. Keep the upstream desktop entry and leave the firewall policy
unchanged. Remove the override when both upstream paths are generated correctly.

## Filen

The desktop and Mac use the Rust Filen CLI (public beta). The
[package](../../common/pkgs/filen.nix) hash-pins the official Linux musl and
Apple Silicon releases and disables self-updates. It is not a
[published cache target](../nixos-server.md#targets-and-publication-boundary).

Both `filen-sync` services run two-way sync continuously with `--no-input` and
the managed `nixcfg-sync-pairs.json`. If a root is missing, the CLI fails instead
of creating it unattended. Sync conflicts and held deletions need operator review.
Files replaced or deleted locally go to `.filen-sync-trash` for 30 days;
remote deletions go to the Filen drive's trash. The CLI writes dotfile exclusions
to `.filenignore`, which is itself synchronized.

### Cut over from the TypeScript CLI

On a fresh install, skip step 1 and start with login after activation.

1. Stop the old services on [Linux](../nix.md#filen-sync) and [macOS](../ne.md#filen-sync)
   before switching either host. Preserve protected backups of the legacy config
   and `sync` state (including `~/.filen-cli` if used), local sync roots, and a
   recoverable cloud copy. Do not copy one host's sync database to the other.
2. After an approved switch, use the host's default config directory and no
   profile override. Run `filen whoami` there: it tries to import the old login,
   or prompts for a fresh one. Accept **Keep me logged in?** to save it in the
   system keyring. Decline an on-disk auth export if the keyring is unavailable;
   fix keyring access before continuing. Confirm the account with
   `filen --no-input whoami`.
3. From that directory, run `filen --no-input sync --dry-run ./nixcfg-sync-pairs.json`.
   The plan makes no file transfers or sync deletions, but can modify local
   `.filenignore` files and register pairs in `sync-engine.db`. The CLI tries
   to import the old baseline by the exact local and remote path strings.
   If a known baseline was not imported, any entries were skipped, or the plan
   shows unexpected changes, leave the service disabled and investigate.
4. Only after reviewing the plan on each host, create `.nixcfg-sync-enabled`
   in its CLI config directory and follow that host's startup instructions.
   Monitor the first pass before removing any backup. To pause, remove the
   marker and stop the job; stop it before using `filen logout` or planning again.
   If reverting, stop both Rust jobs first. A Nix rollback doesn't roll back
   synced files or sync state; reconcile both roots before resuming the old client.

## Telegram proxy

`common/pkgs/tg-ws-proxy.nix` packages only the headless
`tg-ws-proxy` server. Its runtime dependencies are certifi, cryptography, HTTPX
and HTTP/2. The wheel declares `MIT` and includes upstream's `LICENSE` file
via PEP 639. Dependency metadata excludes tray-only requirements. No platform
tray entry points, UI modules or updater are shipped. The optional `--log-file`
path retains `utils.logging_setup`.

## Project and editor ownership

External projects own their toolchains. Prefer official tools and native package
launchers rather than introducing wrapper scripts or changing shared PATH to
repair a project's environment. Shared Neovim/toolchains belong to
[common guidance](../../common/AGENTS.md); macOS applications belong to
[Darwin guidance](../../hosts/ne/AGENTS.md).

The native VTube Studio OpenDeck plugin, property inspector, tests and static
Linux packaging belong to [rikkichy/vts-opendeck](https://github.com/rikkichy/vts-opendeck),
not this checkout. This repository only pins and exposes its package.
See [OpenDeck](opendeck.md) for sandbox boundaries and the
[plugin operator runbook](../nix.md#opendeck-vtube-studio-native) for installation.
