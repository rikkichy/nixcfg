# Shared configuration

All three hosts import `common/modules/shell.nix`; `nix` and `ne` also import `neovim.nix`, `spotify.nix`, `chrome-profile.nix`, and `ssh.nix`. Reference: [docs/shared.md](../docs/shared.md).

## Ownership

- `common/modules/nh.nix` — system-level `nh`, `NH_FLAKE=/etc/nixos`, flakes (all 3 hosts).
- `common/modules/shell.nix` — portable CLI packages (including `antigravity-cli`), Fish/Starship/zoxide/fzf/direnv, micro, imports `omp.nix`.
- `common/modules/omp.nix` + `common/dotfiles/omp/` + `.omp/` — Nix-managed `omp` launcher (`bun x @oh-my-pi/pi-coding-agent@latest` with `.omp/config.yml`), Fish PATH precedence + `pic`/`pir` abbreviations, rules (`nixcfg-host.md`, `efficient-development.md`, `adhd.md`), `AGENTS.md`, extensions (`nixcfg-execution.js`, `larp.js`, `public-ip.js`, `system-load.js`, `doc-check.js`), skills (`mattpocock-skills`) + upstream license, and `lsp.json` under `~/.omp/agent/`.
- `common/modules/{neovim,lazyvim,language-servers}.nix` — Neovim (`LazyVim` default + `NVIM_APPNAME=nvim`), shared repo LSPs (`nixd` evaluates `nixcfgPath` + current host HM options; `qmlls` Linux-only so Qt never enters Darwin).
- `common/modules/spotify.nix` — build-time Spicetify color-only patch + writable `~/.config/spicetify/colors.css`.
- `common/modules/chrome-profile.nix` — absent-only Chrome `Default` profile seed ([browser reference](../docs/reference/browser.md)).
- `common/dotfiles/matugen/` — shared Linux/Darwin palette templates ([matugen guidance](dotfiles/matugen/AGENTS.md)).
- `common/modules/nixos-*.nix` — Linux-only shared modules (Limine for server, YubiKey FIDO2/sudo/udev/pcscd/polkit/`yubikey-tool`, NetworkManager/Avahi, Mihomo + nftables kill switch).

## Constraints

- Move config here only when shared across hosts; keep platform/host-specific lifecycle (Brew/Bun PATH, Foot OSC, Linux overlays) in `hosts/<host>/`.
- Keep Neovim's Node provider tool-scoped and Darwin `rustup` mutable/project-owned; never expose editor runtimes as global toolchains or add `devShells`.
- For YubiKey changes, preserve single `cryptroot` mapping, host-specific `pam://<hostname>`, and password fallback ([docs/nix-security.md](../docs/nix-security.md)).
- For Mihomo (`nixos-mihomo*.nix`, `hosts/ne/modules/{system/mihomo,home/vpn}.nix`, `dotfiles/mihomo.yaml`, `pkgs/{mihomo-config,mihomo-template.nix,vpn.nix,vpn-edit-config.nix}`), read [docs/reference/mihomo.md](../docs/reference/mihomo.md): keep secrets + hardware UUID runtime-only, TUN name synchronized per platform (`mihomo` on Linux, `utun198` on Darwin), paired `PROXY`+`REJECT` rules, and authenticated loopback control.
