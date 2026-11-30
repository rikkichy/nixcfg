# Darwin Host

`ne` = `aarch64-darwin`, primary user `rii`, home `/Users/rii`, checkout
`/etc/nixos`. Read applicable operator section in [the macOS guide](../../docs/ne.md)
before consequential action. Paths below repository-relative.

Separately approved activation on configured Mac:
`nh darwin switch --hostname ne`.
Uses shared `NH_FLAKE=/etc/nixos` default.
Keep `--hostname ne` when local hostname ≠ flake attribute.
Explicit checkout: `nh darwin switch path:/etc/nixos --hostname ne`.
Before `nh` exists, complete guide's prerequisite backups + obtain approval.
Then bootstrap as normal user with
`nix run --inputs-from path:. nixpkgs#nh -- darwin switch path:. --hostname ne`.

## Ownership

| Source | Owns |
|---|---|
| `hosts/ne/default.nix` | identity, user, Fish login shell, Touch ID sudo, system imports, state version |
| `hosts/ne/home.nix` | Home Manager imports, Darwin CLI packages + Nix-packaged GUI apps |
| `hosts/ne/modules/system/nix.nix` | upstream Nix + content-addressed derivations |
| `common/modules/nh.nix` | system-wide nh, NH_FLAKE + flakes, shared with both Linux hosts |
| `hosts/ne/modules/system/homebrew.nix` | Brew formulae, casks, taps, App Store apps + BetterGlobeKey/Ollama services |
| `hosts/ne/modules/system/preferences.nix` | native preferences, application firewall + per-power-source pmset activation |
| `hosts/ne/modules/home/shell.nix` | Homebrew + Bun PATH integration |
| `hosts/ne/modules/home/ghostty.nix` | Ghostty package (`pkgs.ghostty-bin`) + settings |
| `hosts/ne/modules/home/matugen.nix` | Matugen config + wallpaper-theme |
| `hosts/ne/modules/home/marta.nix` | official Marta launcher wrapper |
| `hosts/ne/modules/home/keyboard.nix` | BetterGlobeKey config deployment |
| `hosts/ne/modules/home/discord.nix` | Vanilla Nix-packaged Discord + native module staging for Finder |
| `hosts/ne/modules/home/spotify.nix` | post-copy Spotify palette link + non-destructive native updater guard |
| `hosts/ne/modules/home/tg-ws-proxy.nix` | loopback Telegram proxy launchd agent with fixed public secret |
| `hosts/ne/modules/home/filen.nix` | `filen-cli` + two-way Filen sync launchd agent |
| `hosts/ne/dotfiles/` | Marta template + keyboard config |

`flake.nix` imports nix-darwin + Home Manager's Darwin module together, with
`useGlobalPkgs`, `useUserPackages`, `.before-nix-darwin` backup suffix.
Never import Linux overlay, systemd modules, PAM policy or host secrets.
Keep state versions fixed unless deliberately performing compatibility migration.

## Package and shell boundaries

- Homebrew must already exist at `/opt/homebrew`. Activation installs declared
  inventory but neither updates/upgrades nor removes it (`cleanup = "none"`).
  Removing declaration ≠ uninstall. After approved activation + runtime checks, verify
  Brew dependents + deployed login shell before separately approved, targeted
  duplicate removal. Never run blanket Brew cleanup.
- Home Manager deploys Ghostty, Prism, Chrome, Obsidian, LocalSend,
  qBittorrent, Audacity via existing `copyApps`. Prefer nixpkgs; use Brew only when
  nixpkgs lacks working aarch64-darwin build or signing matters.
- Neovim from shared module; no macOS GUI editor or file associations
  managed. Existing Zed file associations preserved unless user changes them.
- See [homebrew.nix](modules/system/homebrew.nix) for Brew + App Store inventory.
  Ollama = Brew formula because nixpkgs builds it without MLX runner.
- Read [shared guidance](../../common/AGENTS.md) for portable CLI packages, fonts,
  Zed, project/toolchain boundaries. Never duplicate them in Brew or expose
  editor-scoped runtimes as global project toolchains.
  Rustup Nix-managed, with mutable, project-owned toolchains. Keep
  `/opt/homebrew/opt/rustup/bin` out of host shell config.
  For project setup, read [project environments](../../docs/ne.md#project-environments) + project's guide.
- Home Manager does not migrate existing account login shells.
  Before approved migration, read [shell migration](../../docs/ne.md#updates-and-shell-migration) and [bootstrap](../../docs/ne.md#bootstrap).
  Verify Nix Fish registered + runnable. Preserve unmanaged startup files + existing backups.

## Preferences, keyboard and file handling

- Preferences belong to `preferences.nix`, not second login script. Power
  activation uses `pmset -b` and `-c` separately. Preserve battery/charger policy.
  Some defaults need logout or app restart. Evaluation ≠ live proof.
- BetterGlobeKey = Brew-managed service. Native Globe action disabled so
  only that service switches input sources. Config from
  `hosts/ne/dotfiles/betterglobekey.yaml`. Accessibility permission user-owned.
  `betterglobekey doctor` checks setup without granting permission automatically.
- Marta's `NSFileViewer` preference affects cooperating reveal actions, not all
  folder opening. Never assign `public.item` or folder types to simulate global
  Finder replacement. `marta` wrapper forwards argv to official launcher.
  Retain two-directory + `--existing-tab` support.
- Marta first-launch preference skips onboarding, not Patreon reminders.
  Never manipulate launch counters or replace application-owned preferences.
  Removing declared default does not clear stored value: guide gives
  explicit `NSFileViewer` removal procedure.
- Never reintroduce Zed-specific file associations. Native associations stay user-owned; no `duti` substitute. Folder/media/archive/PDF/Adobe defaults untouched.

## Ghostty and wallpaper themes

`wallpaper-theme [dark|light]` reads first desktop's wallpaper via
System Events, rejects missing image, runs Matugen with `scheme-content`.
Dark default. No wallpaper watcher or Linux wallpaper service.
Shared terminal template converted to Ghostty syntax in `matugen.nix`,
incl. palette slots 16–18. Read [shared template guidance](../../common/dotfiles/matugen/AGENTS.md)
when changing palette math/templates; never import Linux runtime pipeline.

Generated destinations must stay writable:

- `~/.config/ghostty/themes/Matugen`
- `~/.config/btop/themes/wallpaper.theme`
- `~/Library/Application Support/org.yanex.marta/Themes/Matugen.theme`
- `~/.config/spicetify/colors.css`

Edit templates, not mutable outputs. Read [Ghostty and wallpaper themes](../../docs/ne.md#ghostty-and-wallpaper-themes)
+ [Marta](../../docs/ne.md#marta) for reload/restart + initial selection procedures.
Use exact family `DepartureMono Nerd Font`. Font visibility may need app restart.
Keep Spotify's resource link after `copyApps`. See [update-cache recovery](../../docs/ne.md#spotify-and-spicetify)
before changing user-immutable updater directory.

## Live-session boundaries

Never overwrite live preferences to preview template. Use separate palette destinations.
Switching, Homebrew cleanup, account shell changes, service restarts + power
actions need separate approval.
