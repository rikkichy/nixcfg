{ pkgs, ... }:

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

  time.timeZone = "Europe/Moscow";
}
