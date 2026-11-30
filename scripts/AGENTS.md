# Provisioning and verification scripts

Root `install.nix`, `hysteria-setup.nix`, `attic-setup.nix`, `secureboot-setup.nix`
package these entry points and prepend `scripts/lib.sh` to each script. Its `create` refuses
existing files and symlinks and writes with a private umask. Use their Nix-provided dependencies; no parallel wrappers.
Paths in prose are repository-relative.

## Safety contracts

- Before installer work, read [installation/recovery](../docs/install.md); before authentication or
  firmware work, read [security](../docs/nix-security.md) + [boot/authentication engineering](../docs/reference/boot-auth-secrets.md).
- Fresh installation erases selected disk. Recovery never does. Never rerun erasing installer
  after post-erase failure; preserve mounted target + recovery shell.
- Keep physical device verification, explicit confirmations, pre-erasure checks. Re-evaluate
  actual target hardware/mapping after formatting; source-checkout hardware ≠ installed target.
- Desktop installation restores protected existing sbctl identity; does not mint replacement or
  change firmware trust. Preserve GUID/key/certificate/signature continuity + encrypted offline backups.
- Keep FIDO2 enrollment approvals + password recovery. Never reset tokens, wipe keyslots, bypass
  incompatible hardware, or claim enrollment from config flags alone.
- `secureboot-setup/` = desktop-only native Rust helper. Never apply it to headless server;
  never replace native implementation with shell glue or promise blank-machine bootstrapping.
- Hysteria + Attic procedures live in [the server guide](../docs/nixos-server.md). Preserve restricted
  secret files, explicit client/server roles, scoped cache publishing, independent activation approval.
  Never expose credentials through prompts echoed to logs, dry-run output, arguments, or checkout.

## Checks

Use existing isolated regression checks for changed behavior. Packaged `--help` + installer `--plan`
exercise only those read-only surfaces, not real installation, live PAM, firmware enrollment or cold boot.
Wallpaper checks require [wallpaper reference](../docs/reference/wallpapers.md) + isolated state;
never use live desktop or private credentials as test fixture.
