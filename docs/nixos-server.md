# nixos-server — Headless NixOS

Host `nixos-server` (`x86_64-linux`, user `ri`, persistent encrypted XFS `/`, UEFI Limine via `common/modules/nixos-limine.nix` with 5 s timeout, no desktop session).

## SSH, remote sudo, and console unlock

- NetworkManager DHCP + IPv6 disabled (`common/modules/nixos-networking.nix`; `NetworkManager-wait-online` re-enabled on server); Avahi publishes host address only (`nixos-server.local`); `ghostty.terminfo` and `foot.terminfo` installed.
- Key-only SSH on TCP 22 (`PermitRootLogin = "no"`, password/keyboard-interactive disabled), authorized FIDO2 key declared in `hosts/nixos-server/default.nix`.
- Clients (`common/modules/ssh.nix`) run Home Manager `services.ssh-agent`, connect via `ssh nixos-server` with `AddressFamily = "inet"` (mDNS can advertise an unreachable IPv6 link-local address that stalls before FIDO2 touch), `AddKeysToAgent = true`, and `ForwardAgent = true` scoped to `nixos-server` only, and expose `deploy-server` in Fish (verifies clean `/etc/nixos`, pulls `--ff-only`, switches).
- `pam_rssh` authorizes `sudo` and `sudo-i` via the forwarded SSH agent against `/etc/ssh/authorized_keys.d/$user`; server-local U2F (`pam://nixos-server` in `/etc/u2f-mappings`) and Unix password remain fallbacks.
- Root LUKS unlock requires local console/KVM (server-side FIDO2 token or passphrase); SSH starts only after unlock.

## Services and VPN

- `hosts/nixos-server/modules/system/services.nix`: disables Nix channels, adds Yandex mirror (`priority=39`), preserves XFS durability (`fsync-store-paths = true`, `auto-optimise-store = false`), runs weekly Nix GC (`--delete-older-than 30d`), enables `cryptroot.allowDiscards`, `fstrim`, `xfs_scrub_all` (journald failure drop-ins), `fwupd` (metadata only), `smartd`, `zramSwap`, `notify-failure@` journald logging, weekly `nixcfg-prestage` closure build (populates `/nix/store` without touching `/etc/nixos` or activating), Docker (weekly `autoPrune` with `--all --filter=until=168h`, no `--volumes`; `json-file` logs capped at `25m` × 3), and Moscow timezone (`pcscd`, `ri`-scoped PC/SC polkit, YubiKey CLIs, and `yubikey-tool` come from `common/modules/nixos-yubikey.nix`). `hosts/nixos-server/home.nix` prints a Fish SSH login health banner (key service states, `/` disk usage, failed units, pending kernel reboot, dirty `/etc/nixos`).
- Shared Mihomo + fail-closed egress guard (`common/modules/nixos-mihomo.nix`): same routing and [private subscription inputs](nix-security.md#mihomo-private-inputs) / [Mihomo contract](reference/mihomo.md) as `nix`, without desktop picker.
- OMP (`omp` launcher, rules, extensions, skills, and `lsp.json`) comes from `common/modules/omp.nix`; `hosts/nixos-server/default.nix` allows unfree `obsidian-headless`.

## OpenBot and Obsidian Headless (`hosts/nixos-server/modules/system/openbot.nix`)

- `obsidian-sync` runs continuous `obsidian-headless` sync as `ri` at `~/vaults/Obsidian` (ordered after `mihomo.service`; waits for `.obsidian`). Provision interactively with `ob login` + `ob sync-setup`; `obsidian-vault-ready.path` starts `obsidian-sync` and `docker-openbot-server` automatically once `.obsidian` appears.
- `docker-openbot-server` runs pinned `ghcr.io/nightly-labs/openbot` (`hosts/nixos-server/pkgs/openbot/default.nix`, analytics disabled via `common/pkgs/openbot/disable-analytics.mjs`, seccomp profile, `--pids-limit=512`, `--memory=4g`, no published ports).
- Container sees only the `bindfs` vault view managed by `openbot-vault-view.service` (`/run/openbot-vault` → `/vault`, `.obsidian` masked by read-only tmpfs, mapped to `ri`, coupled to `docker-openbot-server` via `bindsTo`/`partOf` for clean reloads). `/etc/nixos` is not mounted into OpenBot.

## Ingress, Pocket ID, and Headscale (`hosts/nixos-server/modules/system/ingress.nix`)

- Traefik terminates HTTPS on TCP `80`/`443` with a Let's Encrypt wildcard cert for `kror.net` / `*.kror.net` via Njalla DNS-01 (`NJALLA_TOKEN` + `ACME_EMAIL` in `/etc/traefik/acme.env`, `0600 root:traefik`; `traefik-acme-ready.path` starts `traefik` and `oauth2-proxy` once the file exists; local DNS-01 propagation checks are disabled with a 30 s delay because Mihomo hijacks port 53).
- `id.kror.net` (Pocket ID on `127.0.0.1:1411`) and `hs.kror.net` (Headscale on `127.0.0.1:8085`, MagicDNS `ts.kror.net`, `extra_records` resolving `jellyfin`/`sonarr`/`qbt.kror.net` to `100.64.0.1`, Pocket ID OIDC with PKCE) stay reachable before Tailscale connects so devices can authenticate onto the tailnet. `jellyfin.kror.net`, `sonarr.kror.net`, and `qbt.kror.net` are gated by Traefik's `private-only` `ipAllowList` (loopback, RFC1918 LAN, and `100.64.0.0/10` Tailscale).
- `networking.hosts."127.0.0.1"` maps all five `*.kror.net` FQDNs locally so server-side OIDC discovery hits local Traefik TLS without NAT hairpinning.
- `pocket-id-init.service` generates `/var/lib/oidc/{pocket-id-encryption.key,pocket-id-api.key,oauth2-proxy-cookie-secret}` absent-only (`0400 root:root`). `oidc-provision.service` uses Pocket ID's local REST API (`STATIC_API_KEY`) to idempotently create groups (`jellyfin-admin`, `jellyfin-users`) and PKCE OIDC clients (`headscale`, `sonarr`, `jellyfin`, `qbittorrent`) plus per-service `0400` secret files under `/var/lib/oidc/`. After completing Pocket ID's initial `/setup`, restarting `oidc-provision` and `sonarr` binds the Pocket ID admin `sub` into `/var/lib/oidc/sonarr.env` (`SONARR__AUTH__METHOD=Oidc`) and adds the admin to `jellyfin-admin`.
- `services.tailscale` runs on `nixos-server` (UDP `41641` open, `tailscale0` trusted, `mihomo_guard` permits `tailscale0` and `100.64.0.0/10`); join with `sudo tailscale up --login-server=https://hs.kror.net --accept-dns=false`.

## Media stack (`hosts/nixos-server/modules/system/media.nix`)

- Native `jellyfin` (`127.0.0.1:8096` via Traefik), `sonarr` (`127.0.0.1:8989`), and `qbittorrent` (`127.0.0.1:8080`, direct LAN ports closed) share group `media` (with `ri`) over `/srv/media/{downloads,Anime,TVShows}` (`2775 root:media` via `systemd.tmpfiles.rules`). `sonarr` and `qbittorrent` run with `UMask = 0002` so hardlinks succeed across users under `fs.protected_hardlinks`; `sonarr` keeps `StateDirectoryMode = 0700` to keep `config.xml` private.
- OIDC wiring: `sonarr` uses native Sonarr 5.0 OIDC (`https://id.kror.net`, callback `/signin-oidc`, secret/admin binding from `/var/lib/oidc/sonarr.env`); `jellyfin` installs `aussierk/jellyfin-plugin-oidc` v2.1.0.1 (`SSO-OIDC-Authentication`, seeded absent-only with Pocket ID provider, `AllowLoopbackAuthority = true`, `ClientSecretFile = /var/lib/oidc/jellyfin-secret`, and `jellyfin-admin`/`jellyfin-users` RBAC mappings); `qbittorrent` sits behind `oauth2-proxy` (`127.0.0.1:4180`, PKCE OIDC on `qbt.kror.net`) with `WebUI\Address=127.0.0.1` and `WebUI\LocalHostAuth=false` so Sonarr still connects directly on loopback.
- `qbittorrent` seeds `/var/lib/qBittorrent/qBittorrent/config/qBittorrent.conf` absent-only (`DefaultSavePath=/srv/media/downloads`, Auto TMM enabled, reverse proxy trusted on `127.0.0.1`).
- `media-wire.service` runs as `sonarr:media` after all three services start, idempotently registers `/srv/media/Anime` and `/srv/media/TVShows` as Sonarr root folders, wires qBittorrent (`127.0.0.1:8080`, category `tv-sonarr`) into Sonarr when absent, and seeds Jellyfin `Anime` and `TVShows` TV-show libraries (`EnableRealtimeMonitor = true`) before Jellyfin's first-time setup wizard is completed.
