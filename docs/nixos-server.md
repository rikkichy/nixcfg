# nixos-server — Headless NixOS

Host `nixos-server` (`x86_64-linux`, user `ri`, persistent encrypted XFS `/`, UEFI Limine via `common/modules/nixos-limine.nix` with 5 s timeout, no desktop session).

## SSH, remote sudo, and console unlock

- NetworkManager DHCP + IPv6 disabled (`common/modules/nixos-networking.nix`); Avahi publishes host address only (`nixos-server.local`).
- Key-only SSH on TCP 22 (`PermitRootLogin = "no"`, password/keyboard-interactive disabled), authorized FIDO2 key declared in `hosts/nixos-server/default.nix`.
- Clients (`common/modules/ssh.nix`) connect via `ssh nixos-server` with `AddressFamily = "inet"` (mDNS can advertise an unreachable IPv6 link-local address that stalls before FIDO2 touch) and `ForwardAgent = true` scoped to `nixos-server` only. Load handle `~/.ssh/nixos-server` into the client SSH agent (`ssh-add ~/.ssh/nixos-server`).
- `pam_rssh` authorizes `sudo` and `sudo-i` via the forwarded SSH agent against `/etc/ssh/authorized_keys.d/$user`; server-local U2F (`pam://nixos-server` in `/etc/u2f-mappings`) and Unix password remain fallbacks.
- Root LUKS unlock requires local console/KVM (server-side FIDO2 token or passphrase); SSH starts only after unlock.

## Services and VPN

- `hosts/nixos-server/modules/system/services.nix`: disables Nix channels, adds Yandex mirror (`priority=39`), preserves XFS durability (`fsync-store-paths = true`, `auto-optimise-store = false`), runs weekly Nix GC (`--delete-older-than 30d`), enables `cryptroot.allowDiscards`, `fstrim`, `xfs_scrub_all` (journald failure drop-ins), `fwupd` (metadata only), `smartd`, `zramSwap`, `yubikey-manager`, `age-plugin-yubikey`, `pcscd` (polkit scoped to `ri`), Docker (weekly `autoPrune` with `--all --filter=until=168h`, no `--volumes`; `json-file` logs capped at `25m` × 3), and Moscow timezone.
- Shared Mihomo + fail-closed egress guard (`common/modules/nixos-mihomo.nix`): same routing and [private subscription inputs](nix-security.md#mihomo-private-inputs) / [Mihomo contract](reference/mihomo.md) as `nix`, without desktop picker.
- Antigravity CLI (`agy`) and global plugins come from `common/modules/antigravity.nix`; `hosts/nixos-server/default.nix` allows unfree `antigravity-cli` and `obsidian-headless`.

## OpenBot and Obsidian Headless (`hosts/nixos-server/modules/system/openbot.nix`)

- `obsidian-sync` runs continuous `obsidian-headless` sync as `ri` at `~/vaults/Obsidian` (ordered after `mihomo.service`; waits for `.obsidian`). Provision interactively with `ob login` + `ob sync-setup`.
- `docker-openbot-server` runs pinned `ghcr.io/nightly-labs/openbot` (`hosts/nixos-server/pkgs/openbot/default.nix`, analytics disabled via `common/pkgs/openbot/disable-analytics.mjs`, seccomp profile, no published ports).
- Container sees only `bindfs` views `/run/openbot-vault` → `/vault` (`.obsidian` masked by read-only tmpfs) and `/run/openbot-nixcfg` → `/nixcfg` (`.git` read-only), mapped to `ri` with `og-w` on created checkout files.
- **Trust boundary**: writes to `/nixcfg` become root by proxy when `nh os switch path:/etc/nixos` runs; review agent edits with `git status`/`git diff` before evaluating.
- **Activation quirk**: `bindfs` cannot remount on `Options=` reload; if a mount unit fails reload, run `sudo systemctl restart /run/openbot-vault /run/openbot-nixcfg docker-openbot-server` then `nh os switch`.
