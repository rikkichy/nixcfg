# Darwin host `ne`

`aarch64-darwin`, user `rii`, home `/Users/rii`, checkout `/etc/nixos`. Reference: [docs/ne.md](../../docs/ne.md).
Activate: `nh darwin switch --hostname ne` (keep `--hostname ne` when local hostname ≠ flake attribute).

## Ownership

- `default.nix` — identity, `allowUnfreePredicate`, Fish login shell, Touch ID sudo, state version (`6`).
- `home.nix` — Home Manager imports, Darwin CLI packages, Nix GUI apps (`copyApps`).
- `modules/system/{nix,homebrew,preferences}.nix` — Nix/CA derivations, Brew/MAS inventory, macOS defaults + `pmset` + `.mobileconfig` profiles.
- `modules/home/{shell,ghostty,matugen,marta,keyboard,discord,spotify,tg-ws-proxy,filen}.nix` — host integrations; `dotfiles/` holds Marta template + BetterGlobeKey config.

## Constraints

- Never import Linux overlays, systemd modules, PAM policy, or host secrets. Keep state versions fixed.
- Prefer Nixpkgs (`copyApps`); use Homebrew only when Nixpkgs lacks a working Darwin build or signing/MLX matters (`ollama` Brew formula links `mlx-c`). Keep `cleanup = "none"`, `autoUpdate = false`, `upgrade = false`; never run blanket `brew cleanup`.
- Keep `com.apple.symbolichotkeys` user-owned (so nix-darwin does not overwrite `noswoosh`'s Ctrl+arrow bindings) and `mmathys/tap/noswoosh` cask-scoped. Never manage macOS GUI editor/file associations or add `duti`.
- Keep BetterGlobeKey log path absolute (`~` is not expanded) and native Globe disabled. Keep Marta `NSFileViewer` without `public.item`/folder overrides, and preserve native first-launch flag without touching launch counters.
- Keep `hosts/ne/modules/home/spotify.nix` post-`copyApps` `colors.css` link and `uchg` updater guard.
- Keep generated palette outputs writable: `~/.config/ghostty/themes/Matugen`, `~/.config/btop/themes/wallpaper.theme`, `~/Library/Application Support/org.yanex.marta/Themes/Matugen.theme`, `~/.config/spicetify/colors.css`. Use exact font family `DepartureMono Nerd Font`.
- Keep `/opt/homebrew/opt/rustup/bin` out of shell config (`rustup` is Nix-managed with `lib.lowPrio`).
