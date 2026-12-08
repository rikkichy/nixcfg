{ writeShellApplication, systemd, cryptsetup, pam_u2f, yubikey-manager, jq, coreutils, gnugrep
, luksDevice ? "/dev/disk/by-label/cryptroot"
, hostName ? "localhost"
, userName ? "ri"
, u2fFile ? "/etc/u2f-mappings"
}:

writeShellApplication {
  name = "yubikey-tool";
  runtimeInputs = [ systemd cryptsetup pam_u2f yubikey-manager jq coreutils gnugrep ];
  text = ''
    luks_device=${builtins.toJSON luksDevice}
    host_name=${builtins.toJSON hostName}
    user_name=${builtins.toJSON userName}
    u2f_file=${builtins.toJSON u2fFile}
    cryptsetup_plugins=${systemd}/lib/cryptsetup
    cleanup_tmp=""
    trap 'if [ -n "$cleanup_tmp" ]; then rm -f -- "$cleanup_tmp"; fi' EXIT

    usage() {
      printf '%s\n' "usage: yubikey-tool [status|add-boot|add-sudo]"
    }

    fail() {
      printf 'ERROR: %s\n' "$*" >&2
      exit 1
    }

    require_root() {
      if (( EUID != 0 )); then
        fail "Run with sudo: sudo yubikey-tool $1"
      fi
    }

    require_tty() {
      if [[ ! -t 0 || ! -t 1 ]]; then
        fail "Interactive terminal required."
      fi
    }

    approve() {
      local answer
      while :; do
        printf '%s [y/N]: ' "$1"
        IFS= read -r answer || fail "Input closed; cancelled."
        case "$answer" in
          y|Y|yes|YES) return 0 ;;
          ""|n|N|no|NO) return 1 ;;
          *) printf 'Enter y or n.\n' ;;
        esac
      done
    }

    select_fido() {
      local listing device description i=0 choice max
      local -a devices=() labels=()
      listing=$(systemd-cryptenroll --fido2-device=list 2>/dev/null || true)
      while read -r device description; do
        [[ $device =~ ^/dev/hidraw[0-9]+$ && -c $device ]] || continue
        devices+=("$device")
        labels+=("$description ($device)")
      done <<< "$listing"
      (( ''${#devices[@]} > 0 )) || fail "No USB-visible FIDO2 token detected."
      if (( ''${#devices[@]} == 1 )); then
        selected_fido=''${devices[0]}
        printf 'Detected FIDO2 token: %s\n' "''${labels[0]}"
        return 0
      fi
      max=''${#labels[@]}
      printf '\nConnected FIDO2 tokens:\n'
      for description in "''${labels[@]}"; do
        i=$((i + 1))
        printf '  %s  %s\n' "$i" "$description"
      done
      while :; do
        printf 'Select token: '
        IFS= read -r choice || fail "Input closed; cancelled."
        if [[ $choice =~ ^[1-9][0-9]*$ && ''${#choice} -le ''${#max} ]] && (( choice <= max )); then
          selected_fido=''${devices[choice - 1]}
          return 0
        fi
        printf 'Choose a listed number, or Ctrl+C to cancel.\n'
      done
    }

    show_status() {
      require_root status
      local listing yk metadata pass_slots fido_count bad_policy perms creds line

      printf 'Host: %s (user: %s)\n' "$host_name" "$user_name"
      printf 'LUKS backing device: %s\n' "$luks_device"
      printf 'PAM U2F mapping file: %s\n\n' "$u2f_file"

      listing=$(systemd-cryptenroll --fido2-device=list 2>/dev/null || true)
      if [ -n "$listing" ]; then
        printf 'Connected FIDO2 tokens:\n%s\n\n' "$listing"
      else
        printf 'Connected FIDO2 tokens: none\n\n'
      fi

      yk=$(ykman list 2>/dev/null || true)
      if [ -n "$yk" ]; then
        printf 'Connected YubiKeys (PC/SC):\n%s\n\n' "$yk"
      fi

      if [[ ! -b $luks_device ]]; then
        printf '[FAIL] LUKS device not found: %s\n' "$luks_device"
      else
        metadata=$(cryptsetup luksDump --dump-json-metadata "$luks_device")
        pass_slots=$(jq -r '
          ([(.tokens // {}) | to_entries[].value.keyslots[]?] | unique) as $tok
          | [(.keyslots // {}) | keys[] | select(. as $k | $tok | index($k) | not)]
          | length
        ' <<< "$metadata")
        fido_count=$(jq -r '
          [(.tokens // {}) | to_entries[] | select(.value.type == "systemd-fido2")] | length
        ' <<< "$metadata")
        bad_policy=$(jq -r '
          [(.tokens // {}) | to_entries[]
            | select(.value.type == "systemd-fido2")
            | select(.value["fido2-clientPin-required"] != false
                or .value["fido2-up-required"] != true
                or .value["fido2-uv-required"] != false)
            | .key] | length
        ' <<< "$metadata")
        if (( pass_slots > 0 )); then
          printf '[OK]   LUKS passphrase slots: %s\n' "$pass_slots"
        else
          printf '[FAIL] LUKS passphrase slots: 0 (recovery passphrase missing)\n'
        fi
        if (( bad_policy > 0 )); then
          printf '[FAIL] LUKS FIDO2 tokens: %s (%s with unexpected PIN/UP/UV policy)\n' "$fido_count" "$bad_policy"
        elif (( fido_count >= 2 )); then
          printf '[OK]   LUKS FIDO2 tokens: %s (backup key enrolled)\n' "$fido_count"
        elif (( fido_count == 1 )); then
          printf '[WARN] LUKS FIDO2 tokens: 1 (no backup key enrolled)\n'
        else
          printf '[FAIL] LUKS FIDO2 tokens: 0\n'
        fi
      fi

      if [[ -L $u2f_file ]]; then
        printf '[FAIL] U2F mapping target is a symlink: %s\n' "$u2f_file"
      elif [[ ! -f $u2f_file ]]; then
        printf '[FAIL] U2F mapping file missing: %s\n' "$u2f_file"
      else
        perms=$(stat -c '%U:%G %a' "$u2f_file")
        if [ "$perms" = "root:root 600" ]; then
          printf '[OK]   U2F mapping permissions: %s\n' "$perms"
        else
          printf '[FAIL] U2F mapping permissions: %s (expected root:root 600)\n' "$perms"
        fi
        line=$(grep -E "^''${user_name}:" "$u2f_file" || true)
        if [ -z "$line" ]; then
          printf '[FAIL] U2F credentials for %s: none\n' "$user_name"
        else
          creds=$(printf '%s' "$line" | tr -cd ':' | wc -c)
          if (( creds >= 2 )); then
            printf '[OK]   U2F credentials for %s: %s (backup key enrolled)\n' "$user_name" "$creds"
          else
            printf '[WARN] U2F credentials for %s: %s (no backup key enrolled)\n' "$user_name" "$creds"
          fi
        fi
      fi
    }

    add_boot() {
      require_root add-boot
      require_tty
      [[ -b $luks_device ]] || fail "LUKS device not found: $luks_device"

      local before after pass_slots before_ids new_token
      before=$(cryptsetup luksDump --dump-json-metadata "$luks_device")
      pass_slots=$(jq -r '
        ([(.tokens // {}) | to_entries[].value.keyslots[]?] | unique) as $tok
        | [(.keyslots // {}) | keys[] | select(. as $k | $tok | index($k) | not)]
        | length
      ' <<< "$before")
      (( pass_slots > 0 )) || fail "Refusing enrollment: no recovery passphrase slot found on $luks_device."

      before_ids=$(jq -c '[(.tokens // {}) | to_entries[] | select(.value.type == "systemd-fido2") | .key]' <<< "$before")
      selected_fido=""
      select_fido

      approve "Enroll $selected_fido into $luks_device (preserving all existing slots/tokens)?" || exit 0
      systemd-cryptenroll "$luks_device" \
        --fido2-device="$selected_fido" \
        --fido2-with-client-pin=no \
        --fido2-with-user-presence=yes \
        --fido2-with-user-verification=no

      after=$(cryptsetup luksDump --dump-json-metadata "$luks_device")
      new_token=$(jq -er --argjson old "$before_ids" '
        [(.tokens // {}) | to_entries[]
          | select(.value.type == "systemd-fido2")
          | select(.key as $k | $old | index($k) | not)
          | select(.value["fido2-clientPin-required"] == false
              and .value["fido2-up-required"] == true
              and .value["fido2-uv-required"] == false)
          | .key]
        | if length == 1 then .[0] else error("unexpected new FIDO2 token policy/count") end
      ' <<< "$after")

      printf '\nTesting new FIDO2 token %s; touch the enrolled key (no PIN expected)...\n' "$new_token"
      LD_LIBRARY_PATH="$cryptsetup_plugins" \
        cryptsetup open --test-passphrase --token-only --token-id "$new_token" "$luks_device"
      printf 'Boot FIDO2 enrollment verified (token %s). Cold boot remains untested until reboot.\n' "$new_token"
    }

    add_sudo() {
      require_root add-sudo
      require_tty
      [[ ! -L $u2f_file ]] || fail "Refusing to modify symlink: $u2f_file"

      local parent existing_line="" entry handle tmp owner line_count line
      parent=$(dirname "$u2f_file")
      [[ -d $parent ]] || fail "Parent directory does not exist: $parent"

      if [[ -e $u2f_file ]]; then
        [[ -f $u2f_file && -r $u2f_file && -s $u2f_file ]] ||
          fail "Existing $u2f_file is unreadable, empty, or not a regular file; inspect manually."
        owner=$(stat -c '%u' "$u2f_file")
        [[ $owner == 0 ]] || fail "Existing $u2f_file is not owned by root; inspect manually."
        line_count=$(grep -c -E "^''${user_name}:" "$u2f_file" || true)
        if (( line_count > 1 )); then
          fail "Multiple $user_name lines in $u2f_file; merge manually."
        elif (( line_count == 1 )); then
          existing_line=$(grep -E "^''${user_name}:" "$u2f_file")
          [[ $existing_line =~ ^''${user_name}:[^:]+,[^:]+ ]] ||
            fail "Existing $user_name line in $u2f_file is malformed; refusing to overwrite."
        fi
      fi

      printf 'Connect ONLY the YubiKey to enroll for sudo on %s (%s).\n' "$host_name" "$u2f_file"
      approve "Proceed with pamu2fcfg enrollment (preserving all existing credentials)?" || exit 0

      umask 077
      if [ -n "$existing_line" ]; then
        printf 'Touch the YubiKey when it blinks...\n'
        entry=$(pamu2fcfg -n --origin="pam://$host_name" --appid="pam://$host_name")
        entry=''${entry%$'\n'}
        [[ $entry == :*,* && $entry != *$'\n'* ]] || fail "Unexpected pamu2fcfg -n output."
        handle=''${entry#:}
        handle=''${handle%%,*}
        if grep -qF -- ":$handle," <<< "$existing_line"; then
          fail "This credential handle is already registered in $u2f_file."
        fi
      else
        printf 'Touch the YubiKey when it blinks...\n'
        entry=$(pamu2fcfg --username="$user_name" --origin="pam://$host_name" --appid="pam://$host_name")
        entry=''${entry%$'\n'}
        [[ $entry == "''${user_name}:"*,* && $entry != *$'\n'* ]] || fail "Unexpected pamu2fcfg output."
      fi

      tmp=$(mktemp "$parent/.u2f-mappings.XXXXXX")
      cleanup_tmp=$tmp
      if [[ -f $u2f_file ]]; then
        if [ -n "$existing_line" ]; then
          while IFS= read -r line || [ -n "$line" ]; do
            if [[ $line == "''${user_name}:"* ]]; then
              printf '%s%s\n' "$line" "$entry"
            else
              printf '%s\n' "$line"
            fi
          done < "$u2f_file" > "$tmp"
        else
          cat "$u2f_file" > "$tmp"
          printf '%s\n' "$entry" >> "$tmp"
        fi
      else
        printf '%s\n' "$entry" > "$tmp"
      fi

      chown root:root "$tmp"
      chmod 0600 "$tmp"
      sync "$tmp"
      mv -f -- "$tmp" "$u2f_file"
      cleanup_tmp=""
      sync "$parent"
      printf 'Updated %s atomically (root:root 0600).\nTest in a separate terminal with: sudo -k && sudo true\n' "$u2f_file"
    }

    case "''${1:-status}" in
      status)   show_status ;;
      add-boot) add_boot ;;
      add-sudo) add_sudo ;;
      -h|--help) usage ;;
      *) usage >&2; exit 2 ;;
    esac
  '';
}
