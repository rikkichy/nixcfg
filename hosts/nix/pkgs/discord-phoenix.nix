{
  appimageTools,
  brotli,
  buildFHSEnv,
  fetchurl,
  gnutar,
  lib,
  runCommand,
  writeShellScript,
}:

let
  version = "0.1.0.2498";
  sunbirdVersion = "0.7.2";

  distro = fetchurl {
    url = "https://development.dl2.discordapp.net/distro/phoenix/development/linux/x64/2.0.1/full.distro";
    hash = "sha256-HBLOjhvHxbapC8wt4s+F9R3gOUfHZTjxF+Q3zo+lI9c=";
  };

  sunbirdLoader = fetchurl {
    url = "https://github.com/sunbird-tools/sunbird/releases/download/v${sunbirdVersion}/libphoenix-linux-x86_64.so";
    hash = "sha256-hfap/6JqUrynlUGTuF1T8G3JWeLfM23AZhaIHlByaz8=";
  };

  sunbirdLicense = fetchurl {
    url = "https://raw.githubusercontent.com/sunbird-tools/sunbird/v${sunbirdVersion}/LICENSE";
    hash = "sha256-ZVzKSmPduoUI0GV72wNcdoJ+kpWPDoelEAFhapd7uZs=";
  };

  contents = runCommand "discord-phoenix-${version}-unpacked" {
    nativeBuildInputs = [
      brotli
      gnutar
    ];
  } ''
    mkdir -p "$out"
    brotli -dc ${distro} | tar -x -C "$out" --strip-components=1 files
    install -Dm755 ${sunbirdLoader} "$out/lib/sunbird/libphoenix.so"
  '';

  launcher = writeShellScript "discord-phoenix-launch" ''
    while [ "''${1:-}" = "--no-runtime" ] || [ "''${1:-}" = "--gate-only" ]; do
      export SUNBIRD_GATE_ONLY=1
      shift
    done
    export LD_PRELOAD="${contents}/lib/sunbird/libphoenix.so''${LD_PRELOAD:+:$LD_PRELOAD}"
    exec "${contents}/bin/discord-phoenix" "$@"
  '';
in
buildFHSEnv (
  appimageTools.defaultFhsEnvArgs
  // {
    pname = "discord-phoenix";
    inherit version;
    targetPkgs =
      p:
      (appimageTools.defaultFhsEnvArgs.targetPkgs p)
      ++ [
        p.glib.bin
        p.libnotify
        p.wl-clipboard
      ];
    extraBwrapArgs =
      (appimageTools.defaultFhsEnvArgs.extraBwrapArgs or [ ])
      ++ [
        "--symlink"
        "/.host-etc/pipewire"
        "/etc/pipewire"
      ];
    runScript = "${launcher}";
    extraInstallCommands = ''
      install -Dm644 ${contents}/share/applications/com.discord.libdiscord.desktop \
        "$out/share/applications/com.discord.libdiscord.desktop"
      printf 'MimeType=x-scheme-handler/discord;\n' >> "$out/share/applications/com.discord.libdiscord.desktop"
      chmod 444 "$out/share/applications/com.discord.libdiscord.desktop"
      cp -r ${contents}/share/icons "$out/share/icons"
      install -Dm444 ${contents}/share/doc/discord-phoenix/ThirdPartyNotices.html \
        "$out/share/licenses/discord-phoenix/ThirdPartyNotices.html"
      install -Dm444 ${sunbirdLicense} \
        "$out/share/licenses/discord-phoenix/SUNBIRD-LICENSE"
    '';
    meta = {
      description = "Discord Phoenix native client with Sunbird loader";
      homepage = "https://sunbird.tools/";
      license = [
        lib.licenses.unfree
        lib.licenses.eupl12
      ];
      mainProgram = "discord-phoenix";
      platforms = [ "x86_64-linux" ];
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    };
  }
)
