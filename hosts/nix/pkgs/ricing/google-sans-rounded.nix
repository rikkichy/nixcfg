{
  lib,
  stdenvNoCC,
  src,
}:

stdenvNoCC.mkDerivation {
  pname = "google-sans-rounded";
  version = "0-unstable-${src.shortRev or "dirty"}";
  inherit src;

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    install -Dm444 -t $out/share/fonts/truetype *.ttf
    runHook postInstall
  '';

  meta = {
    description = "Rounded cut of Google Sans Flex, roundness pushed to 100";
    homepage = "https://github.com/tiwa244/Google-Sans-Rounded";
    license = lib.licenses.ofl;
    platforms = lib.platforms.all;
  };
}
