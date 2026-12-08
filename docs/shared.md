# Shared Configuration

Imported across `nix`, `nixos-server`, and `ne`.

## Rebuild commands (`common/modules/nh.nix`)

Sets `NH_FLAKE=/etc/nixos`, enables flakes, and installs `nh` from root `nixpkgs`:
- `nix`: `nh os switch --no-rom` (or `nh os boot --no-rom` when EAC kernel/NVIDIA changes)
- `nixos-server`: `nh os switch`
- `ne`: `nh darwin switch --hostname ne`

Pass `--no-update-lock-file` to prevent implicit pin updates, or `path:/etc/nixos` to include untracked files.

## Shell and editor (`common/modules/{shell,neovim,lazyvim,language-servers}.nix`)

- `common/modules/shell.nix` (all 3 hosts): portable CLI packages, `antigravity.nix`, Fish abbreviations/aliases (`ls` = `eza`, `cd` = `zoxide`, `har` = `agy --dangerously-skip-permissions`), `direnv` + `nix-direnv`, `fzf`, `starship` (plus session-local `larp [soviet|deep-space]` theme switcher), `btop`, `fastfetch`, `micro`, `nerd-fonts.departure-mono`. Optional local Fish hooks go in `~/.config/fish/user-config.fish`.
- `common/modules/neovim.nix` + `lazyvim.nix` (`nix` and `ne` only): default `nvim` runs LazyVim (plugins/parsers pinned in Nix; Mason and `.lazy.lua` disabled; plugin dir basename must match `pname`; keep `plenary.job` while `todo-comments.nvim` uses it); `NVIM_APPNAME=nvim nvim` selects the plugin-free profile.
- `common/modules/language-servers.nix`: shared LSPs scoped to languages in this repo (`nixd` evaluates `nixcfgPath` system + host Home Manager options; `qmlls` on `nix` only; Darwin uses `rust-analyzer-unwrapped` with mutable Nix-managed `rustup`).
- `common/pkgs/filen.nix`: hash-pinned official Rust Filen CLI (`x86_64-unknown-linux-musl`, `aarch64-apple-darwin`, `--skip-update`). Sync services run with `--no-input` and `nixcfg-sync-pairs.json`, fail on missing roots, write `.filenignore`, and move local deletes to `.filen-sync-trash`.
- `common/pkgs/tg-ws-proxy.nix`: headless `Flowseal/tg-ws-proxy` (`httpx`, `h2`, MIT license via PEP 639, tray deps stripped, version parsed from `proxy/__init__.py`).

## CI and automated updates (`.github/`, `renovate.json`)

- `.github/workflows/ci.yml` (read-only permissions, pinned Action SHAs) evaluates all 3 host `toplevel.drvPath`s (`nix`, `nixos-server`, `ne`) and builds `checks.x86_64-linux.*` (`install`, `secureboot-setup`, `filen`, `mihomo-config`, `vpn`, `tg-ws-proxy`, `waydroid-pinch`, `strata`, `openbot-asar`) on pushes to `main` and PRs.
- `renovate.json` runs daily (`* 0-5 * * *`, `automerge = false`) for `nix` (`flake.lock`, including `google-sans-rounded` and `mignon-icon-theme`), grouped `cargo` crates (`mihomo-config`, `secureboot-setup`, 7-day cooldown), and grouped `github-actions` (pinned SHAs, 7-day cooldown).
- `.github/workflows/update-pkgs.yml` + `.github/scripts/update-pkgs.py` run daily to open/update one PR (`chore/update-packages`, manual merge) for `filen`, `strata`, and coupled `openbot` (verifying `openbot-asar` builds with `disable-analytics.mjs` while keeping `seccomp.json` manual and posting any upstream diff in the PR body).

## Antigravity CLI and global plugins (`common/modules/antigravity.nix`)

- Installs `pkgs.antigravity-cli` (`agy`) on all three hosts (`allowUnfree` on `nix`, `allowUnfreePredicate` on `ne` and `nixos-server`). Updated via `flake.lock`, not `agy update`. `~/.gemini/antigravity-cli/settings.json`, auth, conversations, and `~/.gemini/config/config.json` stay unmanaged.
- Deploys four global plugins under `~/.gemini/config/plugins/` (`recursive = true`):
  - `nixcfg`:
    - `rules/AGENTS.md`: `common/dotfiles/antigravity/rules/efficient-development.md` + host configured identity + `system_load` pre-check rule.
    - `skills/`: custom skills from `common/dotfiles/antigravity/skills/` (`adhd`, adapted from `ayghri/i-have-adhd` [MIT]).
    - `hooks.json`: `SessionStart` (`common/dotfiles/antigravity/hooks/nixcfg-execution.ts` via Nix Bun — SSH/container detection, CPU, RAM), `PreToolUse` on `run_command` (`common/dotfiles/antigravity/hooks/public-ip.ts` — blocks literal `curl`/`wget`/DNS IP lookups including common command wrappers, `vpn ip`, and mutating `vpn` subcommands), and `Stop` (`common/dotfiles/antigravity/hooks/doc-check.ts` — scoped to `nixcfg` checkouts; blocks stop on broken doc links/anchors or deleted-path references, and issues a one-shot doc freshness check when a turn modifies code/config without touching docs).
    - `mcp_config.json`: `system-load` stdio MCP server (`common/dotfiles/antigravity/mcp/system-load-server.ts`, `PS_BIN` = `/bin/ps` on Darwin / `pkgs.procps` on Linux, `ioreg` on Darwin / `nvidia-smi` on Linux).
  - `mattpocock-skills`, `impeccable`, `ponytail`: pinned `flake = false` inputs in `flake.nix`, deployed with upstream license files and independently toggleable via `agy plugin`.

## Discord

- Linux (`hosts/nix/modules/system/applications.nix`) and macOS (`hosts/ne/modules/home/discord.nix`) install vanilla Nixpkgs Discord with `disableUpdater: true`.
- macOS additionally sets `standaloneModules: true`, moves `share/discord/modules` to `Resources/standalone_modules`, and links `bin/Discord` so Finder and terminal launches use the same pinned modules without runtime staging (avoids `Cannot find module 'discord_desktop_core'`). Profile stays app-owned.

## Spotify and Spicetify (`common/modules/spotify.nix`)

- `spicetify-nix` patches Spotify at build time with a color-only Wallpaper theme (no add-ons/custom JS/CSS beyond palette variables; native RTL kept; build checks verify single module loader + matching stylesheet classes).
- Both hosts render `common/dotfiles/matugen/templates/spotify-palette.css` into writable `~/.config/spicetify/colors.css` (seeded if absent). Linux links it in the package; Darwin links it post-`copyApps` in `hosts/ne/modules/home/spotify.nix`.
