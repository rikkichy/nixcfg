{ appimageTools, fetchurl, nodejs, runCommand }:

let
  version = "0.81.3";
  upstream = "https://github.com/nightly-labs/openbot";
  release = appimageTools.extract {
    pname = "openbot";
    inherit version;
    src = fetchurl {
      url = "${upstream}/releases/download/v${version}/OpenBot-${version}-x86_64.AppImage";
      hash = "sha256-nThLg7tgtDBjbg/IKzsC1biznyWdg3ubUXR9u4DjFmQ=";
    };
  };
in
{
  image = "ghcr.io/nightly-labs/openbot@sha256:2acb000972a42a61454ef8eefd23fd36b03ca5af1645e9dc890b16bf21ea6f46";
  seccomp = fetchurl {
    url = "https://raw.githubusercontent.com/nightly-labs/openbot/3555ac0133dd22d624fdd78aa914344abff5b97c/docker/seccomp.json";
    hash = "sha256-ZlKJ5qHEEEX1UWbQsBmTySn3HfeOOjsmTzJSu44LPZ4=";
  };
  asar = runCommand "openbot-${version}-private.asar" { nativeBuildInputs = [ nodejs ]; } ''
    node ${./disable-analytics.mjs} ${release}/resources/app.asar "$out"
  '';
}
