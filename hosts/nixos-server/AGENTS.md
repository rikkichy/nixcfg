# Headless host `nixos-server`

`x86_64-linux` headless server, user `ri`, persistent encrypted XFS `/`, UEFI Limine. Reference: [docs/nixos-server.md](../../docs/nixos-server.md).

## Ownership

- `default.nix` — identity, `allowUnfreePredicate` (`antigravity-cli`, `obsidian-headless`), SSH, `pam_rssh`, explicit imports.
- `hardware.nix` — server storage; `home.nix` — imports only `common/modules/shell.nix` (no desktop/editor modules).
- `modules/system/{services,openbot,ingress,media,vaultwarden}.nix`, `pkgs/openbot/` — server services, Docker, Obsidian Headless, OpenBot container, Traefik/Pocket ID/Headscale/Tailscale ingress, Jellyfin/Sonarr/qBittorrent media stack, and Vaultwarden.

## Constraints

- Keep desktop hardware, UI, and desktop PAM enrollment out of this host. Desktop `secureboot-setup` does not apply here.
- Preserve key-only SSH (`PermitRootLogin = "no"`), `pam_rssh` on `sudo`/`sudo-i` with server-local U2F (`pam://nixos-server`) + Unix password fallback, and single `cryptroot` LUKS mapping with console passphrase fallback.
- Preserve OpenBot's masked `.obsidian` `bindfs` vault view and analytics patch; never mount `/etc/nixos` into OpenBot.
- For Mihomo changes, read [docs/reference/mihomo.md](../../docs/reference/mihomo.md) and [docs/nix-security.md#mihomo-private-inputs](../../docs/nix-security.md#mihomo-private-inputs).
- Keep Docker pruning scoped (no volume pruning) and PC/SC polkit scoped to `ri`.
