{ runCommand, writeText, mihomo, mihomo-config }:
let
  rendered = writeText "mihomo.yaml" (
    builtins.replaceStrings
      [ "@mihomoVersion@" ]
      [ mihomo.version ]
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
