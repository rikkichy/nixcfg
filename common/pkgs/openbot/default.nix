{ fetchurl }:

let
  version = "0.81.3";
  homepage = "https://github.com/nightly-labs/openbot";
in
{
  pname = "openbot";
  inherit version homepage;
  src = fetchurl {
    url = "${homepage}/releases/download/v${version}/OpenBot-${version}-x86_64.AppImage";
    hash = "sha256-nThLg7tgtDBjbg/IKzsC1biznyWdg3ubUXR9u4DjFmQ=";
  };
  analyticsPatch = ./disable-analytics.mjs;
}
