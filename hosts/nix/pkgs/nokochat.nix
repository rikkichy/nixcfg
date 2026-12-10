{
  appimageTools,
  fetchurl,
  lib,
}:

appimageTools.wrapType2 (finalAttrs: {
  pname = "nokochat";
  version = "2.5.2";

  src = fetchurl {
    url = "https://dl.noko.chat/NokoChat-${finalAttrs.version}-x86_64.AppImage";
    hash = "sha256-vLNI3Tt0HaK+4k7JXd1PB6DXK+ZrJu/5oQEpgdA55fo=";
  };

  extraInstallCommands = ''
    install -Dm444 ${finalAttrs.contents}/chat.noko.NokoChat.desktop "$out/share/applications/chat.noko.NokoChat.desktop"
    substituteInPlace "$out/share/applications/chat.noko.NokoChat.desktop" \
      --replace-fail 'Exec=NokoChat' 'Exec=nokochat'
    install -Dm444 ${finalAttrs.contents}/nokochat.png "$out/share/pixmaps/nokochat.png"
  '';

  meta = {
    description = "Roleplay chat desktop client";
    homepage = "https://noko.chat";
    license = lib.licenses.unfree;
    mainProgram = "nokochat";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
