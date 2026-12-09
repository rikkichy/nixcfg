{
  stdenv,
  writeShellApplication,
  neovim,
  mihomo,
  mihomo-config,
  coreutils,
  gnused,
}:
let
  isDarwin = stdenv.hostPlatform.isDarwin;
  tunDevice = if isDarwin then "utun198" else "mihomo";
  tunGso = if isDarwin then "false" else "true";
  dnsNameserver = if isDarwin then "9.9.9.9" else "system";
  deviceOs = if isDarwin then "macOS" else "Linux";
  verOs = if isDarwin then "macOS" else "NixOS";
  deployHint = if isDarwin then "nh darwin switch" else "ns (or nh os switch --no-rom)";
in
writeShellApplication {
  name = "vpn-edit-config";
  runtimeInputs = [
    neovim
    mihomo
    mihomo-config
    coreutils
    gnused
  ];
  text = ''
    path="''${1:-}"
    if [ -z "$path" ] || [ ! -f "$path" ]; then
      echo "Missing Mihomo template path." >&2
      read -r -p "Press Enter to close..." _ || true
      exit 1
    fi
    before=$(sha256sum "$path" | cut -d' ' -f1)
    tmp=$(mktemp -d)
    trap 'rm -rf -- "$tmp"' EXIT
    mkdir -p "$tmp/providers"
    printf 'proxies: []\n' > "$tmp/providers/primary.yaml"
    printf 'proxies: []\n' > "$tmp/providers/quattro.yaml"
    while :; do
      nvim "$path"
      after=$(sha256sum "$path" | cut -d' ' -f1)
      if [ "$after" = "$before" ]; then
        exit 0
      fi
      sed \
        -e 's|@mihomoVersion@|${mihomo.version}|g' \
        -e 's|@tunDevice@|${tunDevice}|g' \
        -e 's|@tunGso@|${tunGso}|g' \
        -e 's|@dnsNameserver@|${dnsNameserver}|g' \
        -e 's|@deviceOs@|${deviceOs}|g' \
        -e 's|@verOs@|${verOs}|g' \
        "$path" > "$tmp/template.yaml"
      if mihomo-config --check "$tmp/template.yaml" "$tmp/config.yaml" && HOME="$tmp" mihomo -t -d "$tmp" -f "$tmp/config.yaml"; then
        printf '\nMihomo template valid. Deploy with: %s\n' "${deployHint}"
        read -r -p "Press Enter to close..." _ || true
        exit 0
      fi
      printf '\nMihomo template validation failed.\n'
      read -r -p "Re-open in nvim? [Y/n]: " answer || answer=n
      case "''${answer:-y}" in
        y|Y|yes|YES) ;;
        *) exit 0 ;;
      esac
    done
  '';
}
