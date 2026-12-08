# shellcheck shell=bash

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

approve() {
  local answer
  while :; do
    printf '%s [y/N]: ' "$1"
    IFS= read -r answer || fail 'Input closed; cancelled.'
    case "$answer" in
      y|Y|yes|YES) return 0 ;;
      ''|n|N|no|NO) return 1 ;;
      *) printf 'Enter y or n.\n' ;;
    esac
  done
}

create() {
  [[ ! -e $1 && ! -L $1 ]] || fail "Refusing to overwrite existing path: $1"
  ( umask 077; set -o noclobber; cat > "$1" )
}

setup_traps() {
  umask 077
  trap 'report_exit "$?"' EXIT
  trap 'printf "\nInterrupted. Leaving disks, mappings, mounts and recovery files untouched.\n" >&2; exit 130' INT
  trap 'printf "\nInterrupted. Leaving disks, mappings, mounts and recovery files untouched.\n" >&2; exit 143' TERM
}
