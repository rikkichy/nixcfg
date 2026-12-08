{ config, pkgs, ... }:

{
  homebrew = {
    enable = true;
    global.brewfile = true;
    taps = [
      "mmathys/tap"
    ];
    brews = [
      {
        name = "betterglobekey";
        restart_service = "changed";
      }
      {
        name = "ollama";
        restart_service = "changed";
      }
    ];
    casks = [
      "fluidvoice"
      "marta"
      {
        name = "mmathys/tap/noswoosh";
        trusted = true;
      }
      "steam"
      "wallspace"
      "yubico-authenticator"
    ];
    masApps.Bitwarden = 1352778147;
    onActivation = {
      cleanup = "none";
      autoUpdate = false;
      upgrade = false;
      extraEnv.HOMEBREW_NO_ANALYTICS = "1";
    };
  };

  environment.systemPackages = [
    (pkgs.writeShellApplication {
      name = "brew-upgrade";
      runtimeInputs = [ pkgs.mas ];
      text = ''
        export HOMEBREW_NO_ANALYTICS=1
        export PATH="${config.homebrew.prefix}/bin:$PATH"
        ${config.homebrew.prefix}/bin/brew update
        exec ${config.homebrew.prefix}/bin/brew bundle install --file="${config.environment.variables.HOMEBREW_BUNDLE_FILE}"
      '';
    })
  ];
}
