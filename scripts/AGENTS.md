# Provisioning helpers

`install.nix` prepends `scripts/lib.sh` (`create` refuses existing files/symlinks with private umask) to `scripts/install.sh`; `secureboot-setup.nix` builds Rust helper `scripts/secureboot-setup/`. Read [docs/install.md](../docs/install.md) and [docs/nix-security.md](../docs/nix-security.md) before changing them.

## Invariants

- Fresh install erases one selected disk after physical device verification, lock, and `ERASE` confirmation; recovery never erases. Never rerun erasing installer after a post-erase failure.
- Re-evaluate target hardware/UUIDs after formatting; on `nix`, generate `hardware.nix` before Preservation bind mounts.
- Desktop install restores an explicitly supplied `/var/lib/sbctl` backup (validating GUID/keys/certs/expiry, never minting replacements or changing firmware trust) and verifies installed `systemd-boot` binaries against `cachyos-eac-signing-key`.
- Preserve mandatory FIDO2 boot/sudo approvals and passphrase/password fallbacks; never wipe keyslots or reset tokens.
- `scripts/secureboot-setup/` is a desktop-only Rust helper (never apply to `nixos-server` or replace with shell glue); keep immutable-flag restoration on exit/signal and existing backup preservation.
- `--help` and `--plan` exercise read-only paths only.
