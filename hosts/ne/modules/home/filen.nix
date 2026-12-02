{ config, inputs, lib, pkgs, ... }:

let
  home = config.home.homeDirectory;
  filen = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.filen;
  configPath = "Library/Application Support/filen-cli";
  syncPairs = pkgs.writeText "filen-sync-pairs.json" (builtins.toJSON [
    {
      local = "${home}/Pictures/Wallpapers";
      remote = "/Sync/Pictures/Wallpapers";
      mode = "twoWay";
      excludeDotFiles = true;
    }
    {
      local = "${home}/Movies/Animated Wallpapers";
      remote = "/Sync/Videos/AnimatedWallpapers";
      mode = "twoWay";
      excludeDotFiles = true;
    }
  ]);
in

{
  home.packages = [ filen ];
  home.file."${configPath}/nixcfg-sync-pairs.json".source = syncPairs;

  launchd.agents.filen-sync = {
    enable = true;
    config = {
      ProgramArguments = [
        (lib.getExe filen)
        "--no-input"
        "--quiet"
        "sync"
        "${syncPairs}"
      ];
      WorkingDirectory = "${home}/${configPath}";
      KeepAlive.PathState."${home}/${configPath}/.nixcfg-sync-enabled" = true;
      ThrottleInterval = 30;
      ProcessType = "Background";
      StandardOutPath = "${home}/Library/Logs/filen-sync.log";
      StandardErrorPath = "${home}/Library/Logs/filen-sync.log";
    };
  };
}
