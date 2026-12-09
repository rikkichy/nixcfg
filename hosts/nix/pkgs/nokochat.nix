{
  appimageTools,
  fetchurl,
  lib,
}:

appimageTools.wrapType2 (finalAttrs: {
  pname = "nokochat";
  version = "2.4.0";

  src = fetchurl {
    url = "https://dl.noko.chat/NokoChat-${finalAttrs.version}-x86_64.AppImage";
    hash = "sha256-rAp6mJMEsDok22vWe5APrK1qn8HS8aA6c58AE9PWiLM=";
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
