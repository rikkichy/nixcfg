{
  nix.settings = {
    experimental-features = [ "ca-derivations" ];
    auto-optimise-store = false;
  };
  nix.channel.enable = false;
  nix.gc = {
    automatic = true;
    interval = [ { Weekday = 7; Hour = 3; Minute = 15; } ];
    options = "--delete-older-than 30d";
  };
}
