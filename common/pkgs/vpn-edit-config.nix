{
  writeShellApplication,
  neovim,
  mihomo,
  mihomo-config,
  coreutils,
  gnused,
}:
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
      sed 's|@mihomoVersion@|${mihomo.version}|g' "$path" > "$tmp/template.yaml"
      if mihomo-config --check "$tmp/template.yaml" "$tmp/config.yaml" && HOME="$tmp" mihomo -t -d "$tmp" -f "$tmp/config.yaml"; then
        printf '\nMihomo template valid. Deploy with: ns (or nh os switch --no-rom)\n'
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
