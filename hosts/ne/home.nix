{ lib, pkgs, ... }:

{
  imports = [
    ../../common/modules/chrome-profile.nix
    ../../common/modules/spotify.nix
    ./modules/home/spotify.nix
    ./modules/home/discord.nix
    ../../common/modules/shell.nix
    ../../common/modules/ssh.nix
    ../../common/modules/neovim.nix
    ./modules/home/shell.nix
    ./modules/home/ghostty.nix
    ./modules/home/marta.nix
    ./modules/home/matugen.nix
    ./modules/home/keyboard.nix
    ./modules/home/ollama.nix
    ./modules/home/tg-ws-proxy.nix
    ./modules/home/filen.nix
    ./modules/home/vpn.nix
  ];

  home.stateVersion = "26.05";
  home.packages = with pkgs; [
    ast-grep
    cabextract
    cmake
    fd
    ffmpeg
    git-filter-repo
    google-chrome
    idb-companion
    imagemagick
    innoextract
    libpq
    localsend
    obsidian
    openssh
    pipx
    pngquant
    poppler
    potrace
    prismlauncher
    qbittorrent
    railway
    (lib.lowPrio rustup)
    _7zz
    tmux
    unar
    uv
    yt-dlp
  ];
}
