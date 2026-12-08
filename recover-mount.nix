{ writeShellApplication, nix, jq, util-linux, cryptsetup, coreutils, findutils
, nixLuks, nixEsp, serverLuks, serverEsp
}:
writeShellApplication {
  name = "nixcfg-recover-mount";
  runtimeInputs = [ nix jq util-linux cryptsetup coreutils findutils ];
  text = ''
    export NIXCFG_NIX_LUKS=${builtins.toJSON nixLuks}
    export NIXCFG_NIX_ESP=${builtins.toJSON nixEsp}
    export NIXCFG_SERVER_LUKS=${builtins.toJSON serverLuks}
    export NIXCFG_SERVER_ESP=${builtins.toJSON serverEsp}
  '' + builtins.readFile ./scripts/recover-mount.sh;
}
