# Linux Installation and Recovery

Applies to x86_64 NixOS hosts `nix` and `nixos-server`. Fresh installation erases the selected disk; recovery never does.

## Guided installer (`install.nix`, `scripts/install.sh`)

Run from a networked x86_64 UEFI NixOS live ISO with Secure Boot disabled and a USB-visible FIDO2 YubiKey:

```sh
sudo nix --extra-experimental-features 'nix-command flakes' run path:.#install
```

Read-only surfaces: `--help`, `--list-disks`, `--plan` (do not prove installation, PAM, or cold boot).

What the installer enforces:
- Runs fast checks first (USB-visible FIDO2 selection/approval, desktop `/var/lib/sbctl` backup path with tab-completion retry, unused disk selection) before snapshotting the repo and running `nix build --dry-run`.
- Refuses mounted disks, active device-mapper/RAID holders, swap, live-media backing devices, mounted Btrfs members, and unresolved usage; locks the target disk and rechecks identity/diskseq after `ERASE` confirmation.
- Creates GPT + 4 GiB FAT32 ESP + LUKS2/XFS (`cryptroot`).
  - `nix`: tmpfs `/`, encrypted XFS at `/persist`, `/boot` mounted `fmask=0077,dmask=0077`, bind mounts for `/nix`, `/home`, and every directory in `preservation.preserveAt."/persist".directories`.
  - `nixos-server`: persistent encrypted XFS at `/`, `/boot` mounted `fmask=0077,dmask=0077`.
- Builds an independent `ri`-owned Git checkout in `/mnt/etc/nixos` tracking `origin/main` (fetches objects rather than copying `.git`, preserving local tracked/nonignored edits and marking new files intent-to-add).
- Generates `hosts/<host>/hardware.nix` **before** any bind mounts on `nix` (so Preservation mounts are never duplicated) after `udevadm trigger --action=change --settle`, and validates evaluated `cryptroot` + filesystem UUIDs against live `cryptsetup luksUUID` / `blkid`.
- Desktop `nix` requires a protected backup of `/var/lib/sbctl` outside the checkout (validated for ownership, permissions, GUID, non-expired matching PK/KEK/db pairs, staged in `/run/nixcfg-install.*/sbctl`, restored to `/mnt/persist/var/lib/sbctl`). After `nixos-install`, verifies `/mnt/boot/EFI/systemd/systemd-bootx64.efi` and `/mnt/boot/EFI/BOOT/BOOTX64.EFI` with `sbverify` against the evaluated `cachyos-eac-signing-key` CA certificate.
- Runs evaluated `systemd.services.userborn.serviceConfig` commands via `nixos-enter` on `nix` (`nixos-install` does not run Userborn), sets nonempty `root` and `ri` passwords, verifies the LUKS passphrase independently of tokens, performs mandatory FIDO2 boot + sudo enrollment (`O_EXCL` on `/persist/etc/u2f-mappings` for `nix`, `/etc/u2f-mappings` for `nixos-server`), and offers optional `[y/N]` prompts for a backup YubiKey and hidden-stdin Mihomo URL provisioning.
- Removes its private `/run/nixcfg-install.*` workspace on clean exit-0 success and retains it on failure; never auto-reboots; never rerun after a post-erase failure (keep `/mnt` and recovery shell).

## Offline recovery (`recover-mount.nix`, `scripts/recover-mount.sh`)

Run the non-erasing recovery mounter from an x86_64 UEFI NixOS live ISO (`nix` or `nixos-server`, defaulting to device UUIDs from `hosts/<host>/hardware.nix` with optional `--host`, `--luks`, `--esp` overrides):

```sh
sudo nix --extra-experimental-features 'nix-command flakes' run path:.#recover-mount
```

Manual `nix` recovery equivalent (LUKS backing `/dev/disk/by-uuid/7f0ee47d-3794-4ec0-a006-f8eea8fc471a`, ESP `/dev/disk/by-uuid/612D-84DE`):

```bash
cryptsetup open /dev/disk/by-uuid/7f0ee47d-3794-4ec0-a006-f8eea8fc471a cryptroot
mount -t tmpfs -o mode=0755,size=4G tmpfs /mnt
install -d -m 0755 /mnt/persist /mnt/boot
mount -t xfs /dev/mapper/cryptroot /mnt/persist
mount -t vfat -o fmask=0077,dmask=0077 /dev/disk/by-uuid/612D-84DE /mnt/boot
for d in /nix /home; do install -d -m 0755 "/mnt$d"; mount --bind "/mnt/persist$d" "/mnt$d"; done
nix eval --no-update-lock-file --json \
  'path:/mnt/persist/etc/nixos#nixosConfigurations.nix.config.preservation.preserveAt."/persist".directories' |
  jq -r '.[] | [.directory, .mode] | @tsv' |
while IFS=$'\t' read -r dir mode; do
  [[ $mode != - ]] || mode=0755
  install -d -m "$mode" "/mnt/persist$dir" "/mnt$dir"
  mount --bind "/mnt/persist$dir" "/mnt$dir"
done
nixos-install --root /mnt --flake path:/mnt/etc/nixos#nix --no-root-passwd --no-update-lock-file --no-channel-copy
```

Constraints:
- Keep exactly one LUKS attribute named `cryptroot` (`boot.initrd.luks.devices."cryptroot"`). Declaring a second attribute for the same partition creates two racing `systemd-cryptsetup@` units that can strand boot.
- Do not bind the whole `/etc` or regenerate `hardware.nix` while Preservation bind mounts are active.

## Adopting a checkout without `.git`

If `/etc/nixos` lacks `.git`, back it up outside `/etc/nixos`, `chown -R ri:users /etc/nixos`, then initialize without touching working files:

```sh
cd /etc/nixos
git init -b installed
git remote add origin https://github.com/rikkichy/nixcfg.git
git fetch origin
git remote set-head origin --auto
git reset --mixed origin/HEAD
```

Review `git diff` (generated `hardware.nix`, local edits) and commit only intended public files.
