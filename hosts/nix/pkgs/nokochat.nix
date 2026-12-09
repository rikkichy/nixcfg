{
  appimageTools,
  fetchurl,
  jdk25,
  lib,
}:

appimageTools.wrapType2 (finalAttrs: {
  pname = "nokochat";
  version = "2.5.1";

  src = fetchurl {
    url = "https://dl.noko.chat/NokoChat-${finalAttrs.version}-x86_64.AppImage";
    hash = "sha256-VmhSERJN+plZH5qqb6lkgVv55xDcmESvA29IoDIMoCo=";
  };

  extraBwrapArgs = [
    "--ro-bind"
    "${jdk25.home}"
    "${finalAttrs.contents}/lib/runtime"
  ];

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
