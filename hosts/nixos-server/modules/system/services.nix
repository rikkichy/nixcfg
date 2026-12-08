{ lib, pkgs, ... }:

let
  scrubFailure = message: {
    User = "root";
    Group = "root";
    SupplementaryGroups = [ "" ];
    ExecStart = [
      ""
      "${pkgs.systemd}/bin/systemd-cat --identifier=xfs-scrub --priority=err ${pkgs.coreutils}/bin/echo ${message}"
    ];
  };
in
{
  nix.channel.enable = false;
  nix.settings = {
    substituters = [ "https://mirror.yandex.ru/nixos?priority=39" ];
    auto-optimise-store = false;
    fsync-store-paths = true;
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  boot.initrd.luks.devices."cryptroot".allowDiscards = true;
  services.fstrim.enable = true;
  services.fwupd.enable = true;
  services.smartd.enable = true;
  zramSwap.enable = true;

  systemd.timers.xfs_scrub_all.wantedBy = [ "timers.target" ];
  systemd.services = {
    NetworkManager-wait-online.enable = lib.mkForce true;
    "notify-failure@" = {
      description = "Record failed service %i to journal";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${pkgs.systemd}/bin/systemd-cat --identifier=unit-failure --priority=err ${pkgs.coreutils}/bin/echo \"Systemd unit failed: %i\"";
      };
    };
    nixcfg-prestage = {
      description = "Pre-stage latest nixos-server closure in the Nix store";
      wants = [ "network-online.target" ];
      after = [ "network-online.target" "mihomo.service" ];
      onFailure = [ "notify-failure@%n" ];
      serviceConfig = {
        Type = "oneshot";
        Nice = 15;
        IOSchedulingClass = "idle";
        ExecStart = "${pkgs.nix}/bin/nix build --no-link --no-write-lock-file github:rikkichy/nixcfg#nixosConfigurations.nixos-server.config.system.build.toplevel";
      };
    };
    xfs_scrub_all_fail.serviceConfig = scrubFailure
      "XFS scrub-all failed -- inspect journalctl -u xfs_scrub_all.service";
    "xfs_scrub_fail@" = {
      overrideStrategy = "asDropin";
      serviceConfig = scrubFailure
        "XFS metadata scrub failed for %f -- inspect journalctl -u xfs_scrub@%i.service";
    };
    "xfs_scrub_media_fail@" = {
      overrideStrategy = "asDropin";
      serviceConfig = scrubFailure
        "XFS media scrub failed for %f -- inspect journalctl -u xfs_scrub_media@%i.service";
    };
  };

  environment.systemPackages = with pkgs; [
    yubikey-manager
    age-plugin-yubikey
  ];

  services.pcscd.enable = true;
  security.polkit = {
    enable = true;
    extraConfig = ''
      polkit.addRule(function (action, subject) {
        if (subject.user == "ri" && (
              action.id == "org.debian.pcsc-lite.access_pcsc" ||
              action.id == "org.debian.pcsc-lite.access_card")) {
          return polkit.Result.YES;
        }
      });
    '';
  };

  virtualisation.docker = {
    enable = true;
    autoPrune = {
      enable = true;
      flags = [ "--all" "--filter=until=168h" ];
    };
    daemon.settings = {
      log-driver = "json-file";
      log-opts = {
        max-size = "25m";
        max-file = "3";
      };
    };
  };
  users.users.ri.extraGroups = [ "docker" "networkmanager" ];

  systemd.timers.nixcfg-prestage = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "weekly";
      RandomizedDelaySec = "30min";
      Persistent = true;
    };
  };

  time.timeZone = "Europe/Moscow";
}
