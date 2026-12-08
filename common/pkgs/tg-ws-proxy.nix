{
  lib,
  src,
  python3Packages,
}:

let
  versionMatches = lib.concatMap (
    line:
    let
      match = builtins.match ''__version__[[:space:]]*=[[:space:]]*["']([^"']+)["'][[:space:]]*'' line;
    in
    lib.optionals (match != null) match
  ) (lib.splitString "\n" (builtins.readFile "${src}/proxy/__init__.py"));
  version =
    if builtins.length versionMatches == 1 then
      builtins.head versionMatches
    else
      throw "tg-ws-proxy: could not parse __version__ from proxy/__init__.py";
in
python3Packages.buildPythonApplication {
  pname = "tg-ws-proxy";
  inherit version src;

  pyproject = true;

  build-system = [ python3Packages.hatchling ];

  dependencies = with python3Packages; [
    certifi
    cryptography
    httpx
    h2
  ];

  pythonRelaxDeps = true;
  pythonRemoveDeps = [
    "pyperclip"
    "psutil"
    "pillow"
    "customtkinter"
    "pystray"
    "pyobjc-framework-cocoa"
  ];

  pythonImportsCheck = [
    "proxy"
    "proxy.tg_ws_proxy"
    "utils.logging_setup"
  ];

  doCheck = false;

  postPatch = ''
    substituteInPlace pyproject.toml \
      --replace-fail 'license = { name = "MIT", file = "LICENSE" }' 'license = "MIT"
    license-files = ["LICENSE"]' \
      --replace-fail '  "License :: OSI Approved :: MIT License",' "" \
      --replace-fail 'tg-ws-proxy-tray-win = "windows:main"' "" \
      --replace-fail 'tg-ws-proxy-tray-macos = "macos:main"' "" \
      --replace-fail 'tg-ws-proxy-tray-linux = "linux:main"' "" \
      --replace-fail 'packages = ["proxy", "ui", "utils"]' 'packages = ["proxy", "utils"]' \
      --replace-fail '[tool.hatch.build.force-include]
    "windows.py" = "windows.py"
    "macos.py" = "macos.py"
    "linux.py" = "linux.py"' ""

    rm -r ui windows.py macos.py linux.py \
      utils/default_config.py utils/diagnostics.py utils/tray_common.py \
      utils/update_check.py utils/win32_theme.py

    truncate -s 0 utils/__init__.py
  '';

  meta = {
    description = "Local MTProto proxy server for partial bypassing of Telegram loading";
    homepage = "https://github.com/Flowseal/tg-ws-proxy";
    license = lib.licenses.mit;
    mainProgram = "tg-ws-proxy";
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
}
