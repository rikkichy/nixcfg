{ appimageTools, callPackage, fetchurl, nodejs, runCommand }:

let
  release = callPackage ../../../../common/pkgs/openbot { };
  contents = appimageTools.extract {
    inherit (release) pname version src;
  };
in
{
  image = "ghcr.io/nightly-labs/openbot@sha256:2acb000972a42a61454ef8eefd23fd36b03ca5af1645e9dc890b16bf21ea6f46";
  seccomp = fetchurl {
    url = "https://raw.githubusercontent.com/nightly-labs/openbot/3555ac0133dd22d624fdd78aa914344abff5b97c/docker/seccomp.json";
    hash = "sha256-ZlKJ5qHEEEX1UWbQsBmTySn3HfeOOjsmTzJSu44LPZ4=";
  };
  asar = runCommand "openbot-${release.version}-private.asar" { nativeBuildInputs = [ nodejs ]; } ''
    node ${release.analyticsPatch} ${contents}/resources/app.asar "$out"
  '';
}
