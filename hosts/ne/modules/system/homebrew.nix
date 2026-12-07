{
  homebrew = {
    enable = true;
    taps = [
      "mmathys/tap"
    ];
    brews = [
      {
        name = "betterglobekey";
        start_service = true;
      }
      {
        name = "ollama";
        start_service = true;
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
}
