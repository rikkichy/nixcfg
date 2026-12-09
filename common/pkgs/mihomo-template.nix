{ stdenv, runCommand, writeText, mihomo, mihomo-config }:
let
  isDarwin = stdenv.hostPlatform.isDarwin;
  rendered = writeText "mihomo.yaml" (
    builtins.replaceStrings
      [
        "@mihomoVersion@"
        "@tunDevice@"
        "@tunGso@"
        "@dnsNameserver@"
        "@deviceOs@"
        "@verOs@"
      ]
      [
        mihomo.version
        (if isDarwin then "utun198" else "mihomo")
        (if isDarwin then "false" else "true")
        (if isDarwin then "9.9.9.9" else "system")
        (if isDarwin then "macOS" else "Linux")
        (if isDarwin then "macOS" else "NixOS")
      ]
      (builtins.readFile ../dotfiles/mihomo.yaml)
  );
in
runCommand "mihomo-template.yaml" {
  nativeBuildInputs = [ mihomo-config mihomo ];
} ''
  work=$(mktemp -d)
  mkdir -p "$work/providers"
  printf 'proxies: []\n' > "$work/providers/primary.yaml"
  printf 'proxies: []\n' > "$work/providers/quattro.yaml"
  HOME="$work" mihomo-config --check ${rendered} "$work/config.yaml"
  HOME="$work" mihomo -t -d "$work" -f "$work/config.yaml"
  cp ${rendered} "$out"
''
