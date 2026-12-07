# ne — macOS

Host `ne`: Apple Silicon (`aarch64-darwin`), user `rii`, home `/Users/rii`, checkout `/etc/nixos` (owned by `rii:staff`).
Activate: `nh darwin switch --hostname ne` (keep `--hostname ne` when local hostname differs from flake attribute; bootstrap before `nh`: `nix run --inputs-from path:. nixpkgs#nh -- darwin switch path:. --hostname ne`).

## Packages, apps, and Homebrew

- `hosts/ne/default.nix`: `allowUnfreePredicate` lists `antigravity-cli`, `discord`, `google-chrome`, `obsidian`, `spotify`; Touch ID `sudo` with `reattach = true` (tmux); Fish login shell (`/run/current-system/sw/bin/fish` via `chsh` on existing accounts).
- `hosts/ne/home.nix` deploys Nix GUI apps (Ghostty `ghostty-bin`, Prism, Chrome, Obsidian, LocalSend, qBittorrent, Audacity, Discord, Spotify) via Home Manager `copyApps` into `~/Applications/Home Manager Apps`. `hosts/ne/modules/home/shell.nix` places `${config.home.profileDirectory}/bin` ahead of Homebrew in `PATH` and adds `~/.bun/bin`.
- `hosts/ne/modules/system/homebrew.nix`: requires pre-installed `/opt/homebrew`, `cleanup = "none"`, `autoUpdate = false`, `upgrade = false` (removing a declaration does not uninstall), and `HOMEBREW_NO_ANALYTICS = "1"` (also set in `hosts/ne/default.nix` `environment.variables`).
  - `ollama` (Brew service on `127.0.0.1:11434`): Brew formula links `mlx-c` (nixpkgs sets `OLLAMA_MLX_BACKENDS=""`).
  - `betterglobekey` (Brew service): native Globe action disabled in `preferences.nix`; config in `hosts/ne/dotfiles/betterglobekey.yaml` (log path must be absolute; BetterGlobeKey does not expand `~`). Event tap is created once at startup — if started before Accessibility permission is granted, recover with `brew services restart betterglobekey`. `preferences.nix` owns the full input-source list (US + Russian).
  - `mmathys/tap/noswoosh` (scoped cask trust): animation-free Spaces switching via private APIs (requires Accessibility grant; `com.apple.symbolichotkeys` stays user-owned so nix-darwin does not overwrite noswoosh's Ctrl+arrow bindings). Uninstall via `brew uninstall --cask noswoosh` so its hook restores bindings.
  - `fluidvoice`, `marta`, `steam`, `yubico-authenticator`, `masApps.Bitwarden` (App Store build for Touch ID).
- Rustup is Nix-managed with `lib.lowPrio` (so pinned `rust-analyzer` stays ahead of rustup proxy); project toolchains stay mutable/direnv-scoped.

## System profiles and preferences (`hosts/ne/modules/system/preferences.nix`)

- Per-power-source sleep/energy settings apply via `pmset -b` / `pmset -c` activation script (nix-darwin has no native per-source options); application firewall runs in stealth mode. System defaults write to `/Library/Preferences/com.apple.SoftwareUpdate` (`AutomaticCheckEnabled`, `ConfigDataInstall`, `CriticalUpdateInstall`; `AutomaticallyInstallMacOSUpdates` stays unset) and `/Library/Preferences/com.apple.commerce` (`AutoUpdate`).
- Audacity onboarding/update/splash dialogs disabled via `CustomUserPreferences` with sentinel `9999`.
- **Chrome default-browser profile**: `/etc/nixcfg-chrome-default.mobileconfig` makes `DefaultBrowserSettingEnabled` mandatory (plain `com.google.Chrome` defaults are recommended-only; see [reference/browser.md](reference/browser.md)). Install/remove in **System Settings → General → Device Management** (Nix rollback alone does not uninstall profiles).
- **Apple Intelligence profile**: `/etc/nixcfg-apple-intelligence-off.mobileconfig` restricts Siri/Apple Intelligence via `com.apple.applicationaccess` and UI preference overrides without overriding `com.apple.MobileAsset` download URLs (so macOS Software Update pre-staging stays unblocked).

## Home Manager integrations

- **SSH agent (`hosts/ne/modules/home/shell.nix`)**: runs Nix FIDO-capable `org.nix-community.home.ssh-agent` launchd agent instead of Apple's; `nixos-server` sets `AddKeysToAgent = true` for `~/.ssh/nixos-server`.
- **Ghostty, Marta, and `wallpaper-theme` (`hosts/ne/modules/home/{ghostty,marta,matugen}.nix`)**: `wallpaper-theme [dark|light]` reads desktop 1 wallpaper via System Events and renders writable outputs (`~/.config/ghostty/themes/Matugen`, `~/.config/btop/themes/wallpaper.theme`, `~/Library/Application Support/org.yanex.marta/Themes/Matugen.theme`, `~/.config/spicetify/colors.css`). Marta sets `NSFileViewer` (to restore Finder after removing declaration, run `defaults delete -g NSFileViewer`), keeps native first-launch flag only, and exposes `marta` CLI wrapper (`--existing-tab`, two-dir args).
- **Discord (`hosts/ne/modules/home/discord.nix`)**: vanilla Nixpkgs Discord with `disableUpdater: true` and `standaloneModules: true` (moves `share/discord/modules` into `Resources/standalone_modules` and links `bin/Discord`, avoiding module staging; see [shared.md#discord](shared.md#discord)).
- **Spotify (`hosts/ne/modules/home/spotify.nix`)**: post-`copyApps` activation links `colors.css` (because `copyApps` dereferences external symlinks) and sets `uchg` on empty `~/Library/Application Support/Spotify/PersistentCache/Update` to block self-updates. Activation fails safely if staged updates exist there. Unlock with `/usr/bin/chflags nouchg "$HOME/Library/Application Support/Spotify/PersistentCache/Update"`.
- **Telegram proxy (`hosts/ne/modules/home/tg-ws-proxy.nix`)**: launchd agent `org.nix-community.home.tg-ws-proxy` on `127.0.0.1:1443` with an absent-only `0600` generated secret persisted in `~/.local/state/tg-ws-proxy/secret` (`0700` dir).
- **Filen sync (`hosts/ne/modules/home/filen.nix`)**: launchd agent `org.nix-community.home.filen-sync` using Rust `common/pkgs/filen.nix`, config in `~/Library/Application Support/filen-cli`, gated on `.nixcfg-sync-enabled`, logs in `~/Library/Logs/filen-sync.log`. Stop with `launchctl kill TERM gui/$(id -u)/org.nix-community.home.filen-sync` after removing marker.
