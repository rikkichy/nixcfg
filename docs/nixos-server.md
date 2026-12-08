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
- Antigravity CLI (`agy`) and global plugins come from `common/modules/antigravity.nix`; `hosts/nixos-server/default.nix` allows unfree `antigravity-cli` and `obsidian-headless`.

## OpenBot and Obsidian Headless (`hosts/nixos-server/modules/system/openbot.nix`)

- `obsidian-sync` runs continuous `obsidian-headless` sync as `ri` at `~/vaults/Obsidian` (ordered after `mihomo.service`; waits for `.obsidian`). Provision interactively with `ob login` + `ob sync-setup`; `obsidian-vault-ready.path` starts `obsidian-sync` and `docker-openbot-server` automatically once `.obsidian` appears.
- `docker-openbot-server` runs pinned `ghcr.io/nightly-labs/openbot` (`hosts/nixos-server/pkgs/openbot/default.nix`, analytics disabled via `common/pkgs/openbot/disable-analytics.mjs`, seccomp profile, `--pids-limit=512`, `--memory=4g`, no published ports).
- Container sees only `bindfs` views managed by `openbot-vault-view.service` (`/run/openbot-vault` → `/vault`, `.obsidian` masked by read-only tmpfs) and `openbot-nixcfg-view.service` (`/run/openbot-nixcfg` → `/nixcfg`, `.git` read-only), mapped to `ri` with `og-w` on created checkout files and coupled to `docker-openbot-server` via `bindsTo`/`partOf` for clean reloads.
- **Trust boundary**: writes to `/nixcfg` become root by proxy when `nh os switch path:/etc/nixos` runs; review agent edits with `git status`/`git diff` before evaluating.
