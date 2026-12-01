{ config, inputs, lib, pkgs, ... }:

let
  home = config.home.homeDirectory;
  syncPairs = pkgs.writeText "filen-sync-pairs.json" (builtins.toJSON [
    {
      local = "${home}/Pictures/Wallpapers";
      remote = "/Sync/Pictures/Wallpapers";
      syncMode = "twoWay";
      excludeDotFiles = true;
    }
    {
      local = "${home}/Movies/Animated Wallpapers";
      remote = "/Sync/Videos/AnimatedWallpapers";
      syncMode = "twoWay";
      excludeDotFiles = true;
    }
  ]);
in

{
  home.packages = [
    pkgs.filen-cli
    inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.filen-beta
  ];

  launchd.agents.filen-sync = {
    enable = true;
    config = {
      ProgramArguments = [
        (lib.getExe pkgs.filen-cli)
        "--skip-update"
        "--quiet"
        "sync"
        "${syncPairs}"
        "--continuous"
      ];
      KeepAlive.PathState."${home}/Library/Application Support/filen-cli/.filen-cli-keep-me-logged-in" = true;
      ThrottleInterval = 30;
      ProcessType = "Background";
      StandardOutPath = "${home}/Library/Logs/filen-sync.log";
      StandardErrorPath = "${home}/Library/Logs/filen-sync.log";
    };
  };
}
