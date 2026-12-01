{
  lib,
  stdenvNoCC,
  fetchurl,
  makeBinaryWrapper,
}:

let
  releases = {
    x86_64-linux = {
      target = "x86_64-unknown-linux-musl";
      hash = "sha256-Bh9Xx0/GTPgHWknYSxCmYzNp42qCYu7EmtO59CCEu2w=";
    };
    aarch64-darwin = {
      target = "aarch64-apple-darwin";
      hash = "sha256-M7Hn73QSSqaYG670lOTP4VMM+d91BafDp5r32l06+Cc=";
    };
  };
  release = releases.${stdenvNoCC.hostPlatform.system};
  license = fetchurl {
    url = "https://raw.githubusercontent.com/FilenCloudDienste/filen-rs/b38214667fe5b998e7267e050c5ed21b367bc5ff/LICENSE";
    hash = "sha256-ILBn+G3jdarm2w8oOrLmXeJNU3czuJvVhDLBASWdhM8=";
  };
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "filen-beta";
  version = "0.3.1";

  src = fetchurl {
    url = "https://github.com/FilenCloudDienste/filen-cli-releases/releases/download/${finalAttrs.version}/filen-cli-${finalAttrs.version}-${release.target}";
    inherit (release) hash;
  };

  nativeBuildInputs = [ makeBinaryWrapper ];
  dontUnpack = true;
  dontFixup = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 "$src" "$out/libexec/filen"
    install -Dm644 ${license} "$out/share/licenses/filen-beta/LICENSE"
    makeWrapper "$out/libexec/filen" "$out/bin/filen-beta" \
      --set FILEN_CLI_PROFILE nixcfg-beta \
      --add-flags --skip-update

    runHook postInstall
  '';

  meta = {
    description = "Filen cloud storage command-line client (public Rust beta)";
    homepage = "https://github.com/FilenCloudDienste/filen-rs/tree/filen-cli%40v${finalAttrs.version}/filen-cli";
    license = lib.licenses.agpl3Only;
    mainProgram = "filen-beta";
    platforms = builtins.attrNames releases;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
