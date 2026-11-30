# Shared configuration

All three hosts import `common/modules/shell.nix` from their `home.nix`.
Desktop + Mac also import `common/modules/neovim.nix`. Server does not
import editor or desktop modules. Read applicable operator section in
[the shared guide](../docs/shared.md#shared-shell-and-editor) before consequential
action. Paths below are repository-relative.

## Ownership

- `common/modules/nh.nix`: system-level nh package, checkout default + flakes
  for all three hosts, imported from host `default.nix` files, not Home Manager.
- `common/modules/shell.nix`: portable packages, Fish init +
  [OMP startup host context](../docs/shared.md#omp-startup-host-context).
  `common/dotfiles/` owns shared assets. Micro settings generated in shell module.
- `common/dotfiles/omp/nixcfg-execution.js`: runtime execution-context extension
  deployed by shared shell module.
- `common/modules/neovim.nix`: shared Neovim settings, language servers, formatters.
- `common/modules/spotify.nix`: build-time injection + writable palette.
  Keep zero-add-on themes loading matching rewritten JS/CSS through native theme patches.
  Read [Spotify](../docs/shared.md#spotify-and-wallpaper-colors) for operator contract.
- `common/modules/chrome-profile.nix`: create-only `Default` profile seed for
  Google Chrome on desktop + Mac. See [browser reference](../docs/reference/browser.md#profile-seed).
- `hosts/ne/modules/home/shell.nix`: Brew/Bun environment only.
- `hosts/nix/modules/home/foot.nix`: Linux terminal integration. Never move its
  OSC delivery or systemd behavior into portable shell module.

Move config into common only when both hosts use it. Keep host identity,
users, state versions, services, secrets, platform-specific packages in their
host. Linux overlay not available on Darwin. `nixcfgPath` = runtime
checkout `/etc/nixos`, not store source path or evaluation working directory.

## Shell and package rules

Portable package ownership stays with shared shell module. Never repeat
that inventory in system modules or Homebrew. Use Home Manager's native Starship
+ zoxide Fish integrations; they initialize before host terminal setup and
optional `~/.config/fish/user-config.fish`. Fish 4 owns OSC 133 prompt markers.
Keep host PATH additions host-local.

Fish's `ls` = eza alias; `cd` uses zoxide. Account login-shell registration
is system concern, not something Home Manager's Fish config fixes for
existing account. See [Darwin guidance](../hosts/ne/AGENTS.md) for Mac migration + backup constraints.
Use direnv/project flakes for project runtimes. Repo has no
`devShells` output. Never restore external project's toolchain here.

## Neovim ownership and runtime boundaries

- `common/modules/neovim.nix` owns editor package, default profile selection
  + plugin-free `nvim` profile. `common/modules/lazyvim.nix` owns default
  LazyVim profile; Nix supplies its plugins + parsers. Both profiles use `language-servers.nix`.
- Neovim's Node provider is tool-scoped; project toolchains + servers for
  languages this repo does not contain come from direnv.
- Preserve Darwin's Nix-managed rustup with mutable, project-owned toolchains,
  Linux default Rust tools/sources, shared rust-analyzer.
  Project shells may override toolchains. Read [the shared guide](../docs/shared.md#shared-shell-and-editor) for rustup component setup.
- QML language-server support Linux-only. Qt/Quickshell imports = explicit
  binary arguments. Never make Qt a Darwin dependency for Neovim.
- nixd evaluates both system option trees + current host's Home Manager
  options through `nixcfgPath`. Preserve host-specific Home Manager selection.
Native macOS file associations not managed by this checkout.

Source edits do not authorize switch or app restart against user's live session.

## Shared integrations and Linux-only modules

- `common/dotfiles/matugen/` used by Linux + Darwin. Preserve shared
  assignment format, writable generated palettes, distinct ANSI hues.
  Read [palette contract](../docs/reference/palettes.md) before changing consumers.
- `common/pkgs/` owns shared packages, not external projects' dev environments.
  Use [package reference](../docs/reference/packages.md) for runtime packaging.
- `nixos-*.nix` modules remain Linux-only. Shared YubiKey policy adds options to
  existing `cryptroot` mapping, preserves password fallback, uses each
  host's PAM identity; never reuse desktop enrollment on server.
  Read selected host's [desktop](../hosts/nix/AGENTS.md) or [server](../hosts/nixos-server/AGENTS.md) guidance.
- Mihomo desktop-only despite shared source placement. Changes to
  `nixos-mihomo-secrets.nix`, `dotfiles/mihomo.yaml`, `pkgs/mihomo-config/`, or `pkgs/vpn.nix`
  require [networking contract](../docs/reference/mihomo.md).
  Keep secrets + firmware identity runtime-only, serialized safely outside store;
  keep TUN, unmanaged-interface, firewall names synchronized; preserve authenticated loopback control.
