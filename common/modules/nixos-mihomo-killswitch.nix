{ config, lib, pkgs, ... }:

let
  hasIngress = config.services.traefik.enable;
  tailscaleRules = lib.optionalString config.services.tailscale.enable ''
        meta nfproto ipv4 oifname "${config.services.tailscale.interfaceName}" accept
        meta nfproto ipv4 ip daddr 100.64.0.0/10 accept
  '';
  tailscaleOutputRule = lib.optionalString config.services.tailscale.enable ''
        meta nfproto ipv4 meta mark & 0xff0000 == 0x80000 accept
  '';
  ingressReplyOutputRule = lib.optionalString hasIngress ''
        meta nfproto ipv4 ct mark 0x443 meta mark & 0x443 == 0x443 accept
  '';
  ingressChains = lib.optionalString hasIngress ''
      chain prerouting {
        type filter hook prerouting priority -150; policy accept;
        iifname "lo" return
        iifname "mihomo" return
        ${lib.optionalString config.services.tailscale.enable ''iifname "${config.services.tailscale.interfaceName}" return''}
        meta nfproto ipv4 tcp dport { 80, 443 } ct state new ct mark set 0x443
        ${lib.optionalString config.services.tailscale.enable ''meta nfproto ipv4 udp dport ${toString config.services.tailscale.port} ct state new ct mark set 0x443''}
      }
      chain route_out {
        type route hook output priority -150; policy accept;
        meta nfproto ipv4 ct mark 0x443 meta mark set meta mark | 0x443
      }
  '';
  rules = pkgs.writeText "mihomo-killswitch.nft" ''
    destroy table inet mihomo_guard
    table inet mihomo_guard {
      set private_v4 {
        type ipv4_addr
        flags interval
        elements = { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 169.254.0.0/16 }
      }
${ingressChains}      chain output {
        type filter hook output priority -10; policy drop;
        oifname "lo" accept
        meta nfproto ipv4 oifname "mihomo" accept
        meta nfproto ipv4 meta skuid "mihomo" accept
        ip daddr @private_v4 accept
${tailscaleRules}${tailscaleOutputRule}${ingressReplyOutputRule}        ip daddr 255.255.255.255 udp sport 68 udp dport 67 accept
        ip daddr 224.0.0.251 udp dport 5353 accept
        ip daddr 239.255.255.250 udp dport 1900 accept
        counter drop
      }
      chain forward {
        type filter hook forward priority -10; policy drop;
        meta nfproto ipv4 oifname "mihomo" accept
        ip daddr @private_v4 accept
${tailscaleRules}        counter drop
      }
    }
  '';
  loadRules = pkgs.writeShellScript "mihomo-killswitch-load" ''
    set -eu
    ${lib.getExe pkgs.nftables} -f ${rules}
    ${lib.optionalString hasIngress ''
      ${pkgs.iproute2}/bin/ip -4 rule del pref 5000 2>/dev/null || true
      ${pkgs.iproute2}/bin/ip -4 rule add pref 5000 fwmark 0x443/0x443 lookup main
    ''}
  '';
in
{
  assertions = [
    {
      assertion = !config.boot.initrd.network.enable;
      message = "The Mihomo egress guard does not cover initrd networking.";
    }
    {
      assertion = !config.networking.nftables.enable;
      message = "The independent Mihomo egress guard requires the existing iptables firewall, not a ruleset-flushing nftables service.";
    }
  ];

  users.groups.mihomo = { };
  users.users.mihomo = {
    isSystemUser = true;
    group = "mihomo";
  };

  systemd.services.mihomo-killswitch = {
    description = "Fail-closed Mihomo Internet egress guard";
    wantedBy = [ "network-pre.target" ];
    before = [ "network-pre.target" "NetworkManager.service" "mihomo.service" ];
    after = [ "local-fs.target" "systemd-sysusers.service" ];
    unitConfig.DefaultDependencies = false;
    reloadIfChanged = true;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = loadRules;
      ExecReload = loadRules;
    };
  };

  systemd.services.NetworkManager = {
    requires = [ "mihomo-killswitch.service" ];
    after = [ "mihomo-killswitch.service" ];
  };
  systemd.services.mihomo = {
    requires = [ "mihomo-killswitch.service" ];
    after = [ "mihomo-killswitch.service" ];
    serviceConfig.User = "mihomo";
    serviceConfig.Group = "mihomo";
  };
}
