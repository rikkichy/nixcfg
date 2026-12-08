{
  nix.settings = {
    experimental-features = [ "ca-derivations" ];
    extra-substituters = [ "https://mirror.yandex.ru/nixos?priority=39" ];
    max-jobs = "auto";
    cores = 0;
    download-buffer-size = 268435456;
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
