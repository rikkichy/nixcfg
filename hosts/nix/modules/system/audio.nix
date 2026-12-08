{
  security.rtkit.enable = true;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;

    wireplumber.extraConfig."51-ssl2-profile"."monitor.alsa.rules" = [
      {
        matches = [ { "device.name" = "alsa_card.usb-Solid_State_Logic_SSL_2__Mk_II-00"; } ];
        actions.update-props = {
          "api.alsa.use-ucm" = false;
          "device.profile" = "output:analog-surround-21+input:analog-surround-71";
        };
      }
      {
        matches = [
          { "node.name" = "~alsa_(output|input)\\.usb-Solid_State_Logic_SSL_2__Mk_II-00\\..*"; }
        ];
        actions.update-props = {
          "session.suspend-timeout-seconds" = 0;
        };
      }
    ];

    extraConfig.pipewire."90-low-latency"."context.properties" = {
      "default.clock.rate" = 48000;
      "default.clock.allowed-rates" = [ 44100 48000 96000 ];
      "default.clock.quantum" = 256;
      "default.clock.min-quantum" = 64;
      "default.clock.max-quantum" = 2048;
    };

    extraConfig.pipewire."91-ssl-mic"."context.modules" = [
      {
        name = "libpipewire-module-loopback";
        args = {
          "capture.props" = {
            "node.name" = "capture.ssl_mic";
            "target.object" = "alsa_input.usb-Solid_State_Logic_SSL_2__Mk_II-00.analog-surround-71";
            "audio.position" = [ "FL" ];
            "stream.dont-remix" = true;
            "node.passive" = true;
            "node.dont-move" = true;
            "node.dont-fallback" = true;
            "node.linger" = true;
          };
          "playback.props" = {
            "node.name" = "ssl_mic";
            "node.description" = "SSL Mic (Input 1)";
            "media.class" = "Audio/Source";
            "audio.position" = [ "MONO" ];
            "priority.session" = 2500;
          };
        };
      }
    ];

    extraConfig.client."99-discord-phoenix"."stream.rules" = [
      {
        matches = [
          { "node.name" = "discord-playback"; }
          { "node.name" = "discord-capture"; }
        ];
        actions.update-props = {
          "node.async" = false;
          "node.latency" = "1024/48000";
        };
      }
    ];
  };
}
