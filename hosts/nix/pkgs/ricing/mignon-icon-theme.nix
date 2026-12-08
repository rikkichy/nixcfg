{
  lib,
  stdenvNoCC,
  gtk3,
  src,
}:

stdenvNoCC.mkDerivation {
  pname = "mignon-icon-theme";
  version = "0-unstable-${src.shortRev or "dirty"}";
  inherit src;

  nativeBuildInputs = [ gtk3 ];
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    export HOME="$TMPDIR"
    bash install.sh --dark
    mkdir -p "$out/share"
    mv "$HOME/.local/share/icons" "$out/share/icons"
    find "$out/share/icons" -xtype l -delete
    runHook postInstall
  '';

  meta = {
    description = "Flat pastel icons for Linux desktops";
    homepage = "https://github.com/igorfmoraes/Mignon-icon-theme";
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.linux;
  };
}
