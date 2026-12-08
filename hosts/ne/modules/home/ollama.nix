{ config, ... }:

let
  home = config.home.homeDirectory;
in
{
  launchd.agents.ollama = {
    enable = true;
    config = {
      ProgramArguments = [
        "/opt/homebrew/opt/ollama/bin/ollama"
        "serve"
      ];
      EnvironmentVariables = {
        OLLAMA_HOST = "127.0.0.1:11434";
        OLLAMA_FLASH_ATTENTION = "1";
        OLLAMA_KV_CACHE_TYPE = "q8_0";
      };
      WorkingDirectory = "/opt/homebrew/var";
      RunAtLoad = true;
      KeepAlive = true;
      ThrottleInterval = 30;
      StandardOutPath = "${home}/Library/Logs/ollama.log";
      StandardErrorPath = "${home}/Library/Logs/ollama.log";
    };
  };
}
