{ ... }:

{
  imports = [
    ../../../../common/modules/nixos-networking.nix
    ../../../../common/modules/nixos-mihomo.nix
  ];

  networking.modemmanager.enable = false;

  services.tailscale = {
    enable = true;
    openFirewall = true;
    disableUpstreamLogging = true;
  };

  systemd.services.tailscaled.after = [ "mihomo.service" ];

  networking.firewall.interfaces =
    let
      lan = {
        allowedTCPPorts = [ 27036 27037 27040 53317 ];
        allowedUDPPorts = [ 10400 10401 27036 49983 53317 ];
        allowedUDPPortRanges = [ { from = 27031; to = 27035; } ];
      };
    in
    {
      enp11s0 = lan;
      wlp8s0 = lan;
    };
}
