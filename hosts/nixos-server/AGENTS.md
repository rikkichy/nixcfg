# Headless host `nixos-server`

Separate x86_64 NixOS host, user `ri`, console unlock + key-only SSH.
Read [the server guide](../../docs/nixos-server.md) for operations and [shared guidance](../../common/AGENTS.md)
when changing common imports. Paths below repository-relative.

## Ownership

- `default.nix` owns identity, explicit imports, users, SSH + remote sudo policy.
- `hardware.nix` owns server storage; `home.nix` imports portable shell, not desktop modules.
- `modules/system/` owns services, Hysteria, and Attic; `dotfiles/` holds their public templates.
- Keep desktop hardware, PAM enrollment, application ports, and UI out of this host.
- For Mihomo changes, read the [shared routing contract](../../docs/reference/mihomo.md)
  and [server VPN runbook](../../docs/nixos-server.md#vpn-mihomo).

## Access and recovery boundaries

- Preserve key-only SSH, disabled root/password login, root-controlled authorized-key inventory.
  `pam_rssh` on both `sudo` and `sudo-i` requests signatures via forwarded client agent;
  keep server-local U2F + account-password recovery paths.
- Scope agent forwarding to explicit server aliases. Compromised server can request signatures;
  touch proves presence, not which operation requested it. Never approve unexpected touches.
- SSH cannot unlock encrypted root before boot. Keep local console/KVM access, disk passphrase,
  recovery ISO, working generation. Never copy desktop enrollment or disk identifiers.
- Shared YubiKey policy augments existing `cryptroot` mapping. Host-local registration uses
  `pam://<hostname>`, preserves other users/keys; never reset token or retire recovery slots.
- Desktop Secure Boot helper does not support this host. Bootloader migration ≠ reinstall;
  retain working boot files until physical boot/unlock checks pass.

## Service changes and verification

- Network ownership change can drop SSH. Do separately approved activation from console/KVM
  + verify addressing, DNS, fresh SSH connection before giving up recovery access.
- Private credentials + SSH credential handles stay outside Git and store. Home Manager sets
  permissions but does not create or copy keys. Hysteria/Attic provisioning needs separate approval.
- Docker group membership = root-equivalent. Preserve narrow PC/SC access; no volume pruning.
- Use affected host's evaluation/build + isolated service checks; never infer working authentication
  or remote reachability from successful build. Test fresh sudo + password fallback separately after approval.
- Source edits neither activate services nor erase unconfigured workloads or retained application data.
