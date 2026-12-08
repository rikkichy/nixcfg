{
  nix.settings = {
    experimental-features = [ "ca-derivations" ];
    extra-substituters = [ "https://mirror.yandex.ru/nixos?priority=39" ];
    max-jobs = "auto";
    cores = 0;
    connect-timeout = 5;
    stalled-download-timeout = 20;
    download-buffer-size = 268435456;
    min-free = 10 * 1024 * 1024 * 1024;
    max-free = 20 * 1024 * 1024 * 1024;
    auto-optimise-store = false;
  };
  nix.daemonIOLowPriority = true;
  nix.channel.enable = false;
  nix.gc = {
    automatic = true;
    interval = [ { Weekday = 7; Hour = 3; Minute = 15; } ];
    options = "--delete-older-than 30d";
  };
}
