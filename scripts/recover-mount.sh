#!/usr/bin/env bash
set +x
set -euo pipefail

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'HELP'
Usage: nixcfg-recover-mount [--help] [--host nix|nixos-server] [--luks DEVICE] [--esp DEVICE]

Non-erasing offline recovery mounter for nix and nixos-server from an x86_64
UEFI NixOS live ISO. Opens cryptroot and mounts target filesystems at /mnt
without formatting, erasing, or running nixos-install.

--help                  Show this help message and exit (no privileges required).
--host nix|nixos-server Target host (prompted if omitted).
--luks DEVICE           Override LUKS2 backing device (defaults to host hardware.nix).
--esp DEVICE            Override EFI System Partition device (defaults to host hardware.nix).
HELP
}

check_mount_target() {
  [[ ! -L /mnt && ! -e /dev/mapper/cryptroot ]] || fail '/mnt is a symlink or cryptroot already exists; inspect manually.'
  if [[ -d /mnt ]]; then
    [[ $(realpath /mnt) == /mnt ]] || fail 'Unexpected /mnt path.'
    [[ -z $(find /mnt -mindepth 1 -maxdepth 1 -print -quit) ]] || fail '/mnt is not empty; refusing to mount over existing files.'
  elif [[ -e /mnt ]]; then
    fail '/mnt is not a directory.'
  fi
  if findmnt --mountpoint /mnt --noheadings >/dev/null; then
    fail '/mnt is already mounted.'
  fi
}

choose_host() {
  local choice
  printf '\nTarget host to mount for recovery:\n  1  nix (tmpfs / + /persist + Preservation binds)\n  2  nixos-server (persistent XFS /)\n'
  while :; do
    printf 'Select: '
    IFS= read -r choice || fail 'Input closed; cancelled.'
    case "$choice" in
      1) host=nix; return ;;
      2) host=nixos-server; return ;;
      *) printf 'Choose 1 or 2, or Ctrl+C to cancel.\n' ;;
    esac
  done
}

main() {
  local host="" luks_dev="" esp_dev="" directories directory mode_bits backing target
  local -a nixcmd=(nix --extra-experimental-features 'nix-command flakes')

  while (( $# > 0 )); do
    case "$1" in
      -h|--help) usage; return ;;
      --host)
        (( $# >= 2 )) || fail '--host requires a value (nix or nixos-server).'
        host=$2
        shift 2
        ;;
      --luks)
        (( $# >= 2 )) || fail '--luks requires a block device path.'
        luks_dev=$2
        shift 2
        ;;
      --esp)
        (( $# >= 2 )) || fail '--esp requires a block device path.'
        esp_dev=$2
        shift 2
        ;;
      *) fail "Unknown argument: $1 (see --help)." ;;
    esac
  done

  (( EUID == 0 )) || fail 'Recovery mount requires root; --help is read-only.'
  [[ -t 0 && -t 1 ]] || fail 'Recovery mount requires an interactive terminal.'
  [[ $(uname -m) == x86_64 && -d /sys/firmware/efi ]] || fail 'Boot an x86_64 UEFI NixOS live ISO.'
  [[ -e /etc/NIXOS && -d /iso ]] || fail 'Recovery mount is restricted to the NixOS live ISO (/etc/NIXOS and /iso).'
  findmnt --mountpoint /iso --noheadings >/dev/null || fail '/iso is not mounted; cannot establish live-media safety.'

  if [[ -z $host ]]; then
    choose_host
  fi
  case "$host" in
    nix)
      luks_dev=${luks_dev:-${NIXCFG_NIX_LUKS:?Missing nix LUKS device default}}
      esp_dev=${esp_dev:-${NIXCFG_NIX_ESP:?Missing nix ESP device default}}
      ;;
    nixos-server)
      luks_dev=${luks_dev:-${NIXCFG_SERVER_LUKS:?Missing server LUKS device default}}
      esp_dev=${esp_dev:-${NIXCFG_SERVER_ESP:?Missing server ESP device default}}
      ;;
    *) fail "Unsupported host: $host (expected nix or nixos-server)." ;;
  esac

  check_mount_target
  [[ -b $luks_dev ]] || fail "LUKS backing device not found: $luks_dev (override with --luks)."
  [[ -b $esp_dev ]] || fail "ESP device not found: $esp_dev (override with --esp)."

  printf 'Opening LUKS2 container %s as cryptroot (read-only recovery mount; nothing is erased)...\n' "$luks_dev"
  cryptsetup open "$luks_dev" cryptroot
  install -d -m 0755 /mnt

  if [[ $host == nix ]]; then
    mount -t tmpfs -o mode=0755,size=4G tmpfs /mnt
    install -d -m 0755 /mnt/persist /mnt/boot
    mount -t xfs /dev/mapper/cryptroot /mnt/persist
    mount -t vfat -o fmask=0077,dmask=0077 "$esp_dev" /mnt/boot
    for directory in /nix /home; do
      install -d -m 0755 "/mnt/persist$directory" "/mnt$directory"
      mount --bind "/mnt/persist$directory" "/mnt$directory"
    done
    [[ -f /mnt/persist/etc/nixos/flake.nix ]] || fail 'Expected /mnt/persist/etc/nixos/flake.nix; inspect /mnt/persist manually.'
    directories=$("${nixcmd[@]}" eval --no-update-lock-file --json \
      'path:/mnt/persist/etc/nixos#nixosConfigurations.nix.config.preservation.preserveAt."/persist".directories' |
      jq -r '.[] | [.directory, .mode] | @tsv')
    while IFS=$'\t' read -r directory mode_bits; do
      [[ -n $directory ]] || continue
      [[ $mode_bits != - ]] || mode_bits=0755
      backing="/mnt/persist$directory"
      target="/mnt$directory"
      [[ -d $backing ]] || install -d -m "$mode_bits" "$backing"
      [[ -d $target ]] || install -d -m "$mode_bits" "$target"
      mount --bind "$backing" "$target"
    done <<<"$directories"
  else
    mount -t xfs /dev/mapper/cryptroot /mnt
    install -d -m 0755 /mnt/boot
    mount -t vfat -o fmask=0077,dmask=0077 "$esp_dev" /mnt/boot
  fi

  cat <<DONE

Recovery target ($host) mounted at /mnt. Nothing was modified or erased.
Next steps:
  Enter chroot:     nixos-enter --root /mnt
  Reinstall system: nixos-install --root /mnt --flake path:/mnt/etc/nixos#$host --no-root-passwd --no-update-lock-file --no-channel-copy

Do NOT bind the whole /etc or regenerate hardware.nix while Preservation bind mounts are active.
DONE
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
