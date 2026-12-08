#!/usr/bin/env bash
set +x
set -euo pipefail

report_exit() {
  local status=$1
  if (( status == 0 )); then
    if [[ -n ${work:-} && -d $work ]]; then
      rm -rf -- "$work"
    fi
  else
    printf '\nStopped (status %s). Nothing is automatically unmounted, closed, erased again, or unenrolled.\nKeep this root/recovery shell; inspect /mnt and cryptroot before recovery.\n' "$status" >&2
    if [[ -n ${work:-} && -d $work ]]; then
      printf 'Installer workspace retained at %s; remove it after recovery.\n' "$work" >&2
    fi
  fi
}

usage() {
  cat <<'HELP'
Usage: nixcfg-install [--help | --list-disks | --plan] [REPOSITORY]

Without a mode, interactively install nix or nixos-server from a mutable Git
checkout. Run from a trusted, public-source-only checkout on an x86_64 NixOS
UEFI live ISO, with networking and a root KVM terminal:
  sudo nix --extra-experimental-features 'nix-command flakes' run path:.#install

--help        No privilege requirements or device access.
--list-disks  Read-only disk inventory and exclusion reasons; no selection.
--plan        Optional read-only inventory and step outline; no host evaluation.
REPOSITORY    Defaults to the current directory.

Installation ERASES ONE WHOLE DISK after a single ERASE confirmation. It creates
GPT, a 4 GiB FAT32 EFI partition, and passphrase-protected LUKS2/XFS storage.
Desktop nix uses a volatile tmpfs root with persistent system state and /home.
The server keeps its persistent XFS root.
The source checkout is never modified. Its reviewed HEAD and working files
become an independent ri-owned checkout tracking the public origin/main.
Local edits, deletions and nonignored new files are retained.
Source Git hooks/configuration, result links and Python caches are not copied.
Never keep plaintext secrets, private keys or identities in this checkout:
path: flakes include ignored files even before this program starts.
Desktop installation requires a protected backup of the existing /var/lib/sbctl.
Its path is requested and its keys are checked/copied into root-only /run BEFORE
erase, then restored to the target. No signing keys or firmware trust are created.
The private staging directory is removed on success and retained on failure.

Numbered menus select the host, disk and YubiKey. USB/removable targets are
hidden until "Show external disks"; --list-disks includes all exclusion reasons.
Boot and sudo FIDO2 enrollments are REQUIRED; declining either cancels BEFORE erase.
Optional post-install prompts can enroll a backup YubiKey and provision Mihomo
subscription URLs silently from stdin.
Passwords are entered directly into cryptsetup/passwd, never command arguments.
No reboot, forced unmount, enrollment removal, or automatic recovery cleanup.
HELP
}

plan() {
  cat <<'PLAN'
Plan: select host -> select required YubiKey and approve mandatory sudo/boot enrollment
-> desktop: validate and stage existing sbctl backup -> select unused disk
-> snapshot repository and evaluate build plan
-> ERASE confirmation -> recheck disk -> GPT/EFI/LUKS2/XFS
-> mount target root and ESP -> generate hosts/HOST/hardware.nix
-> desktop: bind persistent state -> copy repository -> restore signing keys
-> nixos-install -> desktop: initialize Userborn -> set root and ri passwords
-> approved FIDO2 enrollments -> optional backup YubiKey & Mihomo URL provisioning
-> clean installer workspace on success, retain mounted system and recovery shell; NEVER auto-reboot.

nix is the repository's AMD 9950X3D/NVIDIA desktop, NOT a generic desktop.
nixos-server is the generic headless/KVM host. Both use user ri.
Desktop root is volatile tmpfs; its backing storage is encrypted XFS.
Server root remains persistent XFS.
A build plan is not a completed build or a boot/authentication test. Network,
build, hardware, or token failures can still require recovery after erase.
PLAN
}

classify_disks() {
  jq --arg used "$2" '
    ($used | split("\n") | map(select(length > 0))) as $used |
    [.blockdevices[] | select(.type == "disk") |
      [recurse(.children[]?)] as $nodes |
      . + {reason:
        if any($nodes[]; .ro == true or .ro == 1) then "read-only"
        elif (.name | test("^/dev/(zram|ram)[0-9]+$")) then "RAM device"
        elif any($nodes[]; any(.mountpoints[]?; . != null and . != "")) then "mounted or swap"
        elif any($nodes[]; .type != "disk" and .type != "part") then "active device-mapper/RAID holder"
        elif any($nodes[]; .["maj:min"] as $id | $used | index($id)) then "mounted, source, swap or loop backing device"
        elif any($nodes[]; .fstype == "zfs_member") then "ZFS member; usage cannot be excluded"
        elif .size < 8589934592 then "smaller than 8 GiB"
        else "" end} | del(.children)]
  ' <<<"$1"
}

file_device() {
  local id
  if [[ -b $1 ]]; then
    id=$(lsblk --nodeps --noheadings --raw --output MAJ:MIN "$1") || return 1
  else
    id=$(findmnt --noheadings --raw --output MAJ:MIN --target "$1") || return 1
  fi
  [[ $id =~ ^[0-9]+:[0-9]+$ ]] || return 1
  printf '%s\n' "$id"
}

mounted_btrfs_devices() {
  local entry id
  for entry in /sys/fs/btrfs/*/devices/*/dev; do
    [[ -e $entry ]] || continue
    id=$(cat "$entry") || return 1
    [[ $id =~ ^[0-9]+:[0-9]+$ ]] || return 1
    printf '%s\n' "$id"
  done
}

scan_disks() {
  local blocks used swaps loops file id
  blocks=$(lsblk --json --bytes --paths --output NAME,TYPE,SIZE,VENDOR,MODEL,SERIAL,TRAN,RM,RO,MAJ:MIN,MOUNTPOINTS,FSTYPE) || return 1
  used=$(findmnt --kernel --noheadings --raw --output MAJ:MIN) || return 1
  id=$(mounted_btrfs_devices) || return 1
  used+=$'\n'"$id"
  if [[ -n ${source:-} ]]; then
    id=$(file_device "$source") || return 1
    used+=$'\n'"$id"
  fi
  swaps=$(swapon --show=NAME --noheadings --raw) || return 1
  while IFS= read -r file; do
    [[ -n $file ]] || continue
    file=$(printf '%b' "$file")
    [[ -f $file || -b $file ]] || return 1
    id=$(file_device "$file") || return 1
    used+=$'\n'"$id"
  done <<<"$swaps"
  loops=$(losetup --list --json --output BACK-FILE) || return 1
  loops=$(jq -r '.loopdevices[]?.["back-file"]' <<<"$loops") || return 1
  while IFS= read -r file; do
    [[ -n $file ]] || continue
    [[ -f $file || -b $file ]] || return 1
    id=$(file_device "$file") || return 1
    used+=$'\n'"$id"
  done <<<"$loops"
  classify_disks "$blocks" "$used"
}

disk_label() {
  jq -r '[
    .name,
    ([.vendor, .model] | map(. // "" | gsub("^\\s+|\\s+$"; "")) | map(select(length > 0)) | join(" ")),
    (if .size >= 1000000000000 then
      (((.size / 1099511627776 * 100 | round) / 100 | tostring) + " TiB")
    else (((.size / 1073741824 * 10 | round) / 10 | tostring) + " GiB") end)
  ] | @tsv' <<<"$1"
}

show_disks() {
  local row
  printf '\nWhole disks (including excluded and external devices):\n'
  while IFS= read -r row; do
    printf '%s  %s\n' "$(disk_label "$row")" \
      "$(jq -r 'if .reason == "" then "candidate" else "EXCLUDED: " + .reason end' <<<"$row")"
  done < <(jq -c '.[]' <<<"$disks")
  if (( EUID != 0 )); then
    printf 'Non-root inventory is advisory; root must repeat all usage checks.\n'
  fi
}

choose() {
  local title=$1 label i=0 max
  shift
  max=$#
  printf '\n%s\n' "$title"
  for label in "$@"; do
    i=$((i + 1))
    printf '  %s  %s\n' "$i" "$label"
  done
  while :; do
    printf 'Select: '
    IFS= read -r choice || fail 'Input closed; cancelled.'
    if [[ $choice =~ ^[1-9][0-9]*$ && ${#choice} -le ${#max} ]] &&
      (( choice <= max )); then return; fi
    printf 'Choose a listed number, or Ctrl+C to cancel.\n'
  done
}

confirm_erase() {
  local answer
  printf '\nERASE ALL DATA for %s:\n%s\nSerial: %s\n' "$host" \
    "$(disk_label "$row")" "$(jq -r '.serial // "unknown"' <<<"$row")"
  while :; do
    printf 'Type ERASE (Ctrl+C cancels): '
    IFS= read -r answer || fail 'Input closed; nothing erased.'
    [[ $answer != ERASE ]] || return 0
    printf 'Confirmation did not match; nothing erased.\n'
  done
}

disk_candidates() {
  jq --argjson external "$1" '[.[] | select(.reason == "") |
    select($external or ((.tran != "usb") and (.rm != true) and (.rm != 1)))]' <<<"$disks"
}

select_disk() {
  local external=false candidates count
  local -a labels
  while :; do
    candidates=$(disk_candidates "$external")
    count=$(jq 'length' <<<"$candidates")
    labels=()
    while IFS= read -r row; do labels+=("$(disk_label "$row")"); done < <(jq -c '.[]' <<<"$candidates")
    if [[ $external == false ]]; then labels+=("Show external disks"); fi
    (( ${#labels[@]} > 0 )) || fail 'No unused disks available; use --list-disks for exclusion reasons.'
    choose 'Installation disk (unused whole disks only)' "${labels[@]}"
    if (( choice > count )); then external=true; continue; fi
    row=$(jq -c --argjson index "$((choice - 1))" '.[$index]' <<<"$candidates")
    disk=$(jq -r '.name' <<<"$row")
    return
  done
}

select_fido() {
  local listing device description
  local -a devices=() labels=()
  listing=$(systemd-cryptenroll --fido2-device=list) || listing=''
  while read -r device description; do
    [[ $device =~ ^/dev/hidraw[0-9]+$ && -c $device ]] || continue
    devices+=("$device")
    labels+=("$description ($device)")
  done <<<"$listing"
  (( ${#devices[@]} > 0 )) || fail 'A USB-visible FIDO2 token is required for disk and sudo enrollment.'
  choose 'Required YubiKey / FIDO2 (USB forwarding required)' "${labels[@]}"
  fido=${devices[choice-1]}
  fido_visible "$fido" || fail 'Selected FIDO2 device disappeared.'
}

fido_visible() {
  local listing device found=1
  listing=$(systemd-cryptenroll --fido2-device=list) || return 1
  while read -r device _; do
    if [[ $device == "$1" && $device =~ ^/dev/hidraw[0-9]+$ && -c $device ]]; then found=0; fi
  done <<<"$listing"
  return "$found"
}

check_mount_target() {
  [[ ! -L /mnt && ! -e /dev/mapper/cryptroot ]] || fail '/mnt is a symlink or cryptroot already exists; recover manually.'
  if [[ -d /mnt ]]; then
    [[ $(realpath /mnt) == /mnt ]] || fail 'Unexpected /mnt path.'
    [[ -z $(find /mnt -mindepth 1 -maxdepth 1 -print -quit) ]] || fail '/mnt is not empty; no automatic cleanup.'
  elif [[ -e /mnt ]]; then
    fail '/mnt is not a directory.'
  fi
  if findmnt --mountpoint /mnt --noheadings >/dev/null; then fail '/mnt is already mounted.'; fi
}

validate_signing_state() {
  local directory=$1 invalid key public_key public_certificate guid
  if [[ ! -d $directory || -L $directory ]]; then
    printf 'ERROR: Signing backup must be a real directory.\n' >&2
    return 1
  fi
  invalid=$(find "$directory" \( ! -type d ! -type f -o ! -uid "$EUID" -o -perm /022 \) -print -quit)
  if [[ -n $invalid ]]; then
    printf 'ERROR: Signing backup must contain only owned, non-group/world-writable regular files and directories.\n' >&2
    return 1
  fi
  if [[ ! -s $directory/GUID ]]; then
    printf 'ERROR: Signing backup GUID missing.\n' >&2
    return 1
  fi
  guid=$(<"$directory/GUID")
  if [[ ! $guid =~ ^[[:xdigit:]]{8}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{12}$ ]]; then
    printf 'ERROR: Signing backup GUID is invalid.\n' >&2
    return 1
  fi
  for key in PK KEK db; do
    if [[ ! -s $directory/keys/$key/$key.key || ! -s $directory/keys/$key/$key.pem ]]; then
      printf 'ERROR: Signing backup is missing the %s key/certificate.\n' "$key" >&2
      return 1
    fi
    if [[ -n $(find "$directory/keys/$key/$key.key" -perm /077 -print) ]]; then
      printf 'ERROR: Private signing keys must not be accessible to group/others.\n' >&2
      return 1
    fi
    if ! public_key=$(openssl pkey -in "$directory/keys/$key/$key.key" -passin pass: -pubout 2>/dev/null); then
      printf 'ERROR: Cannot read the %s signing key.\n' "$key" >&2
      return 1
    fi
    if ! public_certificate=$(openssl x509 -in "$directory/keys/$key/$key.pem" -pubkey -noout 2>/dev/null); then
      printf 'ERROR: Cannot read the %s signing certificate.\n' "$key" >&2
      return 1
    fi
    if [[ $public_key != "$public_certificate" ]]; then
      printf 'ERROR: The %s key and certificate do not match.\n' "$key" >&2
      return 1
    fi
    if ! openssl x509 -in "$directory/keys/$key/$key.pem" -checkend 0 -noout >/dev/null; then
      printf 'ERROR: The %s signing certificate has expired.\n' "$key" >&2
      return 1
    fi
  done
}

prepare_signing_state() {
  local backup
  printf '\nRestore existing Secure Boot identity; firmware enrollment is NOT changed.\n'
  while :; do
    printf 'Absolute path to protected sbctl backup directory (outside the checkout, Ctrl+C cancels): '
    IFS= read -e -r backup || fail 'Input closed; cancelled before erase.'
    if [[ $backup != /* ]]; then
      printf 'ERROR: An absolute backup directory is required.\n' >&2
      continue
    fi
    if ! backup=$(realpath -e -- "$backup" 2>/dev/null); then
      printf 'ERROR: Signing backup does not exist.\n' >&2
      continue
    fi
    if [[ $backup == "$source" || $backup == "$source/"* || $backup == "$work" || $backup == "$work/"* ]]; then
      printf 'ERROR: Signing backup must be outside the source checkout and installer workspace.\n' >&2
      continue
    fi
    if ! validate_signing_state "$backup"; then
      printf 'Fix the backup path or permissions and retry, or Ctrl+C to cancel.\n' >&2
      continue
    fi
    break
  done
  mkdir -m 0700 "$work/sbctl"
  cp -a -- "$backup/." "$work/sbctl/"
  chmod 0700 "$work/sbctl"
  validate_signing_state "$work/sbctl" || fail 'Staged signing backup failed validation.'
  printf 'Signing backup staged privately before erase. Firmware trust and cold boot remain untested.\n'
}

plan_enrollment() {
  select_fido
  approve 'Approve required YubiKey enrollment for sudo?' || fail 'Sudo enrollment is required; installation cancelled before erase.'
  approve 'Approve required YubiKey enrollment for disk unlock?' || fail 'Disk enrollment is required; installation cancelled before erase.'
}

enroll_boot() {
  local metadata token
  fido_visible "$fido" || fail 'Selected FIDO2 device disappeared or changed; enrollment stopped.'
  printf '\nEnrolling boot FIDO2; retaining the tested recovery passphrase slot.\n'
  systemd-cryptenroll "$rootpart" --fido2-device="$fido" \
    --fido2-with-client-pin=no --fido2-with-user-presence=yes --fido2-with-user-verification=no
  metadata=$(cryptsetup luksDump --dump-json-metadata "$rootpart")
  token=$(jq -er '[.tokens | to_entries[] | select(.value.type == "systemd-fido2") |
    select(.value["fido2-clientPin-required"] == false and .value["fido2-up-required"] == true and .value["fido2-uv-required"] == false) | .key] |
    if length == 1 then .[0] else error("unexpected FIDO2 token policy/count") end' <<<"$metadata")
  printf '\nTest token-only unlock now; touch the selected token. No PIN is expected.\n'
  LD_LIBRARY_PATH="${NIXCFG_CRYPTSETUP_PLUGINS:?Run the packaged installer}" \
    cryptsetup open --test-passphrase --token-only --token-id "$token" "$rootpart"
  printf '\nRetest the original passphrase after enrollment:\n'
  cryptsetup open --test-passphrase --disable-external-tokens "$rootpart"
  printf 'Live token and passphrase checks passed; cold boot remains UNTESTED.\n'
}

enroll_sudo() {
  local mapping=/mnt/etc/u2f-mappings registration
  if [[ $host == nix ]]; then mapping=/mnt/persist/etc/u2f-mappings; fi
  [[ ! -e $mapping && ! -L $mapping ]] || fail 'Existing /etc/u2f-mappings must be backed up and merged manually, never overwritten.'
  printf '\nSudo enrollment: leave only the intended YubiKey connected; touch it when requested.\n'
  pamu2fcfg --username=ri --origin="pam://$host" --appid="pam://$host" >"$work/u2f-mapping"
  registration=$(<"$work/u2f-mapping")
  [[ $registration == ri:?* && $registration != *$'\n'* ]] || fail 'Unexpected U2F registration output.'
  chmod 0600 "$work/u2f-mapping"
  create "$mapping" <"$work/u2f-mapping"
  chown root:root "$mapping"
  chmod 0600 "$mapping"
  rm -- "$work/u2f-mapping"
  printf 'Sudo registration installed root:root 0600; PAM authentication remains UNTESTED.\n'
}

enroll_backup_yubikey() {
  approve 'Enroll an additional backup YubiKey for boot and sudo now?' || return 0
  local mapping=/mnt/etc/u2f-mappings before_ids after new_token existing extra handle tmp
  if [[ $host == nix ]]; then mapping=/mnt/persist/etc/u2f-mappings; fi
  [[ -f $mapping && ! -L $mapping ]] || fail "Expected existing U2F mapping file at $mapping."
  printf '\nConnect ONLY the backup YubiKey, then press Enter (Ctrl+C cancels)... '
  IFS= read -r _ || fail 'Input closed.'
  select_fido
  before_ids=$(cryptsetup luksDump --dump-json-metadata "$rootpart" |
    jq -c '[(.tokens // {}) | to_entries[] | select(.value.type == "systemd-fido2") | .key]')
  printf '\nEnrolling backup boot FIDO2; retaining existing slots and tokens.\n'
  systemd-cryptenroll "$rootpart" --fido2-device="$fido" \
    --fido2-with-client-pin=no --fido2-with-user-presence=yes --fido2-with-user-verification=no
  after=$(cryptsetup luksDump --dump-json-metadata "$rootpart")
  new_token=$(jq -er --argjson old "$before_ids" '
    [(.tokens // {}) | to_entries[]
      | select(.value.type == "systemd-fido2")
      | select(.key as $k | $old | index($k) | not)
      | select(.value["fido2-clientPin-required"] == false
          and .value["fido2-up-required"] == true
          and .value["fido2-uv-required"] == false)
      | .key]
    | if length == 1 then .[0] else error("unexpected backup FIDO2 token policy/count") end' <<<"$after")
  printf '\nTest backup token-only unlock now; touch the backup YubiKey.\n'
  LD_LIBRARY_PATH="${NIXCFG_CRYPTSETUP_PLUGINS:?Run the packaged installer}" \
    cryptsetup open --test-passphrase --token-only --token-id "$new_token" "$rootpart"
  printf '\nBackup sudo enrollment: keep only the backup YubiKey connected; touch it when requested.\n'
  pamu2fcfg -n --origin="pam://$host" --appid="pam://$host" >"$work/u2f-backup"
  extra=$(<"$work/u2f-backup")
  extra=${extra%$'\n'}
  rm -- "$work/u2f-backup"
  [[ $extra == :*,* && $extra != *$'\n'* ]] || fail 'Unexpected backup pamu2fcfg -n output.'
  existing=$(<"$mapping")
  existing=${existing%$'\n'}
  [[ $existing == ri:?* && $existing != *$'\n'* ]] || fail 'Unexpected existing U2F mapping content.'
  handle=${extra#:}
  handle=${handle%%,*}
  if [[ $existing == *":$handle,"* ]]; then
    fail 'Backup key credential is already present in u2f-mappings.'
  fi
  tmp=$(mktemp "$(dirname "$mapping")/.u2f-mappings.XXXXXX")
  printf '%s%s\n' "$existing" "$extra" >"$tmp"
  chown root:root "$tmp"
  chmod 0600 "$tmp"
  sync "$tmp"
  mv -f -- "$tmp" "$mapping"
  printf 'Backup YubiKey enrolled for boot (token %s) and sudo.\n' "$new_token"
}

provision_mihomo_urls() {
  approve 'Provision Mihomo subscription URLs into target /etc/mihomo now (hidden stdin)?' || return 0
  local mihomo_dir=/mnt/etc/mihomo file label dest url
  if [[ $host == nix ]]; then mihomo_dir=/mnt/persist/etc/mihomo; fi
  install -d -m 0700 -o root -g root "$mihomo_dir"
  for file in subscription.url quattro.url; do
    if [[ $file == subscription.url ]]; then
      label='Primary subscription URL'
    else
      label='Quattro subscription URL'
    fi
    dest="$mihomo_dir/$file"
    [[ ! -e $dest && ! -L $dest ]] || fail "Refusing to overwrite existing $dest."
    while :; do
      printf '%s (hidden, Ctrl+C cancels): ' "$label"
      IFS= read -r -s url || fail 'Input closed.'
      printf '\n'
      url=$(tr -d '[:space:]' <<<"$url")
      if [[ -n $url ]]; then break; fi
      printf 'URL cannot be empty.\n' >&2
    done
    create "$dest" <<<"$url"
    url=''
    chown root:root "$dest"
    chmod 0600 "$dest"
  done
  printf 'Provisioned root:root 0600 Mihomo URL files in target /etc/mihomo.\n'
}

prepare_checkout() {
  local revision file
  local -a source_git=(git -c safe.directory="$source" -C "$source")
  revision=$("${source_git[@]}" rev-parse --verify HEAD)
  mkdir -m 0755 "$work/repo"
  git init --quiet --initial-branch=main --template= "$work/repo"
  git -c safe.directory="$source" -C "$work/repo" fetch --quiet --no-tags \
    "$source" "$revision:refs/remotes/origin/main"
  git -C "$work/repo" reset --quiet --mixed refs/remotes/origin/main
  git -C "$work/repo" remote add origin https://github.com/rikkichy/nixcfg.git
  git -C "$work/repo" branch --quiet --set-upstream-to=origin/main main

  "${source_git[@]}" ls-files --cached --others --exclude-standard --deduplicate -z >"$work/source-files"
  while IFS= read -r -d '' file; do
    if [[ -e $source/$file || -L $source/$file ]]; then printf '%s\0' "$file"; fi
  done <"$work/source-files" >"$work/files"
  tar --create --file="$work/source.tar" --directory="$source" --null --verbatim-files-from \
    --exclude=.git --exclude=result --exclude='result-*' --exclude=__pycache__ \
    --no-recursion --files-from="$work/files"
  tar --extract --file="$work/source.tar" --directory="$work/repo" --no-same-owner
  rm -- "$work/source.tar"
  git -C "$work/repo" ls-files --others --exclude-standard -z >"$work/new-files"
  if [[ -s $work/new-files ]]; then
    git --literal-pathspecs -C "$work/repo" add --intent-to-add \
      --pathspec-from-file="$work/new-files" --pathspec-file-nul
  fi
}

generate_hardware_config() {
  udevadm trigger --action=change --settle "$esp" "$rootpart" /dev/mapper/cryptroot
  nixos-generate-config --root "$1" --show-hardware-config >"$work/hardware.nix"
}

verify_boot_devices() {
  local luks_uuid esp_uuid devices
  luks_uuid=$(cryptsetup luksUUID "$rootpart")
  esp_uuid=$(blkid --probe --match-tag UUID --output value "$esp")
  [[ -n $luks_uuid && -n $esp_uuid ]] || fail 'Cannot read fresh disk UUIDs; refusing installation.'
  devices=$("${nixcmd[@]}" eval --json --no-update-lock-file \
    "path:/mnt/etc/nixos#nixosConfigurations.$host.config" --apply \
    'c: { luks = builtins.mapAttrs (_: v: v.device) c.boot.initrd.luks.devices;
          mounts = builtins.mapAttrs (_: v: {
            inherit (v) device fsType neededForBoot options;
          }) c.fileSystems; }')
  jq -e --arg host "$host" --arg luks "/dev/disk/by-uuid/$luks_uuid" --arg esp "/dev/disk/by-uuid/$esp_uuid" '
    .luks == {cryptroot: $luks} and .mounts."/boot".device == $esp and
    (if $host == "nix" then
      .mounts."/" as $root | .mounts."/persist" as $persist |
      $root.device == "tmpfs" and $root.fsType == "tmpfs" and
      $persist.device == "/dev/mapper/cryptroot" and $persist.fsType == "xfs" and
      $persist.neededForBoot == true and
      .mounts."/nix".device == "/persist/nix" and .mounts."/home".device == "/persist/home" and
      ([.mounts."/nix", .mounts."/home"] | all(
        .fsType == "none" and .neededForBoot == true and
        (.options | index("bind") != null and index("x-gvfs-hide") != null and
          index("X-fstrim.notrim") != null and index("nofail") == null)))
    else .mounts."/".device == "/dev/mapper/cryptroot" end)
  ' <<<"$devices" >/dev/null ||
    fail 'Boot configuration does not match the freshly formatted disk UUIDs; refusing installation.'
}

main() {
  local mode=install selection identity current seq esp row password_status
  local directories directory mode_bits backing target userborn command post_commands eac_ca efi
  local -a nixcmd=(nix --extra-experimental-features 'nix-command flakes')
  if [[ ${1:-} == --help || ${1:-} == -h ]]; then usage; return; fi
  if [[ ${1:-} == --list-disks || ${1:-} == --plan ]]; then mode=${1#--}; shift; fi
  (( $# <= 1 )) || fail 'Expected at most one repository path; see --help.'
  [[ ${1:-} != -* ]] || fail 'Unknown option; see --help.'
  source=$(realpath -e -- "${1:-$PWD}")
  if [[ $mode != install ]]; then
    disks=$(scan_disks) || fail 'Cannot establish disk usage; inventory unavailable (try root). No mutation performed.'
    show_disks
    [[ $mode != plan ]] || plan
    return
  fi
  (( EUID == 0 )) || fail 'Installation requires root; --help and --list-disks are read-only.'
  [[ -t 0 && -t 1 ]] || fail 'Installation requires an interactive terminal (KVM/console).'
  [[ $(uname -m) == x86_64 && -d /sys/firmware/efi ]] || fail 'Boot an x86_64 UEFI NixOS live ISO.'
  [[ -e /etc/NIXOS && -d /iso ]] || fail 'Installation is restricted to the NixOS live ISO (/etc/NIXOS and /iso).'
  findmnt --mountpoint /iso --noheadings >/dev/null || fail '/iso is not mounted; cannot establish live-media safety.'
  [[ -f $source/flake.nix && -f $source/flake.lock && -d $source/.git ]] || fail 'Provide the mutable repository root with .git, flake.nix and flake.lock.'
  check_mount_target
  unset PASSWORD NEWPASSWORD PIN
  export SYSTEMD_COLORS=0 SYSTEMD_PAGER=cat
  setup_traps
  choose 'Host' 'nix (AMD/NVIDIA desktop)' 'nixos-server'
  case "$choice" in 1) host=nix ;; 2) host=nixos-server ;; esac
  [[ -f $source/hosts/$host/hardware.nix ]] || fail 'Selected host hardware source is missing.'
  printf '\nSource: %s — public configuration/encrypted ciphertext only; no private identities.\n' "$source"
  work=$(mktemp -d /run/nixcfg-install.XXXXXX)
  plan_enrollment
  if [[ $host == nix ]]; then prepare_signing_state; fi
  disks=$(scan_disks) || fail 'Cannot establish device usage; refusing erase.'
  select_disk
  [[ -b $disk ]] || fail 'Selected disk is not a block device.'
  identity=$(jq -c '[.name, .["maj:min"], .size, .model, .serial]' <<<"$row")
  seq=$(cat "/sys/class/block/${disk##*/}/diskseq")
  prepare_checkout
  printf '\nEvaluating the selected build plan BEFORE erase (not a full build):\n'
  "${nixcmd[@]}" build --dry-run --no-link --no-update-lock-file "path:$work/repo#nixosConfigurations.$host.config.system.build.toplevel"
  confirm_erase
  exec {disk_lock}<"$disk"
  flock --nonblock "$disk_lock" || fail 'Another process has locked the disk.'
  disks=$(scan_disks) || fail 'Device usage recheck failed.'
  current=$(jq -cer --arg disk "$disk" '.[] | select(.name == $disk and .reason == "") | [.name, .["maj:min"], .size, .model, .serial]' <<<"$disks")
  [[ $current == "$identity" && $(cat "/sys/class/block/${disk##*/}/diskseq") == "$seq" ]] || fail 'Disk identity or use changed; refusing erase.'
  check_mount_target
  parted --script "$disk" -- mklabel gpt mkpart ESP fat32 1MiB 4097MiB set 1 esp on mkpart cryptroot 4097MiB 100%
  blockdev --rereadpt "$disk"
  flock --unlock "$disk_lock"
  exec {disk_lock}<&-
  udevadm settle
  selection=$(lsblk --json --paths --output NAME,TYPE,PARTLABEL "$disk")
  esp=$(jq -er '.blockdevices[0].children | map(select(.type == "part" and .partlabel == "ESP")) | if length == 1 then .[0].name else error("EFI partition missing/ambiguous") end' <<<"$selection")
  rootpart=$(jq -er '.blockdevices[0].children | map(select(.type == "part" and .partlabel == "cryptroot")) | if length == 1 then .[0].name else error("root partition missing/ambiguous") end' <<<"$selection")
  mkfs.fat -F 32 -n BOOT "$esp"
  printf '\nChoose a strong RECOVERY passphrase. Keep it independently of the YubiKey.\n'
  cryptsetup luksFormat --type luks2 --batch-mode --verify-passphrase "$rootpart"
  cryptsetup open "$rootpart" cryptroot
  mkfs.xfs -L nixos /dev/mapper/cryptroot
  install -d -m 0755 /mnt
  if [[ $host == nix ]]; then
    mount -t tmpfs -o mode=0755,size=4G tmpfs /mnt
    install -d -m 0755 /mnt/persist /mnt/boot
    mount /dev/mapper/cryptroot /mnt/persist
    mount -o fmask=0077,dmask=0077 "$esp" /mnt/boot
    generate_hardware_config /mnt
    for directory in /nix /home; do
      install -d -m 0755 "/mnt/persist$directory" "/mnt$directory"
      mount --bind "/mnt/persist$directory" "/mnt$directory"
    done
    directories=$("${nixcmd[@]}" eval --json --no-update-lock-file \
      "path:$work/repo#nixosConfigurations.nix.config.preservation.preserveAt.\"/persist\".directories" |
      jq -r '.[] | [.directory, .mode] | @tsv')
    while IFS=$'\t' read -r directory mode_bits; do
      [[ $mode_bits != - ]] || mode_bits=0755
      backing="/mnt/persist$directory"
      target="/mnt$directory"
      [[ -d $backing ]] || install -d -m "$mode_bits" "$backing"
      [[ -d $target ]] || install -d -m "$mode_bits" "$target"
      mount --bind "$backing" "$target"
    done <<<"$directories"
  else
    mount /dev/mapper/cryptroot /mnt
    install -d -m 0755 /mnt/boot /mnt/etc /mnt/etc/nixos
    mount -o fmask=0077,dmask=0077 "$esp" /mnt/boot
  fi
  cp -a "$work/repo/." /mnt/etc/nixos/
  if [[ $host != nix ]]; then generate_hardware_config /mnt; fi
  rm -- "/mnt/etc/nixos/hosts/$host/hardware.nix"
  install -m 0644 "$work/hardware.nix" "/mnt/etc/nixos/hosts/$host/hardware.nix"
  verify_boot_devices
  if [[ $host == nix ]]; then
    cp -a -- "$work/sbctl/." /mnt/persist/var/lib/sbctl/
    chmod 0700 /mnt/persist/var/lib/sbctl
    validate_signing_state /mnt/persist/var/lib/sbctl || fail 'Restored signing backup failed validation.'
    nixos-install --root /mnt --flake path:/mnt/etc/nixos#nix --no-update-lock-file --no-root-passwd
    eac_ca=$("${nixcmd[@]}" eval --raw --no-update-lock-file \
      path:/mnt/etc/nixos#nixosConfigurations.nix.pkgs.cachyosKernels.cachyos-eac-signing-key)/cachyos-eac-ca.crt
    for efi in /mnt/boot/EFI/systemd/systemd-bootx64.efi /mnt/boot/EFI/BOOT/BOOTX64.EFI; do
      sbverify --cert "/mnt$eac_ca" "$efi" ||
        fail "Installed systemd-boot signature ($efi) does not verify against the CachyOS EAC CA certificate; do not reboot."
    done
    userborn=$("${nixcmd[@]}" eval --json --no-update-lock-file \
      path:/mnt/etc/nixos#nixosConfigurations.nix.config.systemd.services.userborn.serviceConfig)
    command=$(jq -er '.ExecStart' <<<"$userborn")
    nixos-enter --root /mnt -c \
      "USERBORN_MUTABLE_USERS=true USERBORN_PREVIOUS_CONFIG=/var/lib/userborn/previous-userborn.json $command"
    post_commands=$(jq -er '.ExecStartPost[]' <<<"$userborn")
    while IFS= read -r command; do
      nixos-enter --root /mnt -c "$command"
    done <<<"$post_commands"
  else
    printf '\nThe installer will prompt for a nonempty ROOT recovery password:\n'
    nixos-install --root /mnt --flake "path:/mnt/etc/nixos#$host" --no-update-lock-file
  fi
  nixos-enter --root /mnt -c 'chown -R ri:users /etc/nixos'
  if [[ $host == nix ]]; then
    printf '\nSet a nonempty ROOT recovery password:\n'
    nixos-enter --root /mnt -c 'passwd root'
  fi
  password_status=$(nixos-enter --root /mnt -c 'passwd --status root')
  [[ $password_status == 'root P '* ]] || fail 'Root does not have an unlocked password.'
  printf '\nSet a nonempty RI password (required for password recovery):\n'
  nixos-enter --root /mnt -c 'passwd ri'
  password_status=$(nixos-enter --root /mnt -c 'passwd --status ri')
  [[ $password_status == 'ri P '* ]] || fail 'ri does not have an unlocked password.'
  printf '\nConfirm the original LUKS passphrase independently of any token:\n'
  cryptsetup open --test-passphrase --disable-external-tokens "$rootpart"
  enroll_boot
  enroll_sudo
  enroll_backup_yubikey
  provision_mihomo_urls
  sync
  cat <<'DONE'

Installation commands completed. The target stays mounted at /mnt; no reboot.
The Git checkout at /etc/nixos belongs to ri and tracks the public origin/main.
Generated hardware and reviewed local edits remain uncommitted; preserve them.
Keep the root shell, tested recovery ISO and passphrases.
Boot/sudo/desktop authentication is NOT proven by installation.
Before an operator-approved reboot inspect the target crypttab/initrd: exactly
one cryptroot mapping, FIDO2/USB/HID support, no headless/passwordless fallback.
From a separate ri terminal in the target, test sudo AND sudo -i with fresh
sudo -k before EACH attempt: touch/no PIN, no token/correct password, wrong
password, no touch, and an unregistered key. Keep root until failures reject
access and password fallback works. Plan cold-boot token/no-token/no-touch
checks and recovery before leaving the KVM. Do not retire any recovery slot.
On desktop nix, also test logout/relogin with key+touch and no-key/password,
and rejection of invalid credentials. Boot autologin follows either successful
disk-unlock method; disk enrollment does not enroll the separate PAM credential.
Unlock root at the local console with the server-side FIDO2 token or LUKS
passphrase. Ordinary SSH is available only after boot.
PIV identities, private service data and unprovisioned VPN inputs are separate.
Only the explicitly supplied sbctl backup is restored; other private state is not copied.
The VPN kill switch blocks direct Internet egress if Mihomo cannot start.
If Mihomo inputs were not provisioned above, follow the host VPN runbook before reboot.
DONE
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
