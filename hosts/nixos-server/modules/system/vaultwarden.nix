{ ... }:

{
  services.vaultwarden = {
    enable = true;
    domain = "vault.kror.net";
    config = {
      ROCKET_ADDRESS = "127.0.0.1";
      ROCKET_PORT = 8222;
      SIGNUPS_ALLOWED = true;
      INVITATIONS_ALLOWED = false;
      SHOW_PASSWORD_HINT = false;
    };
  };

  systemd.services.vaultwarden = {
    after = [ "mihomo.service" ];
    onFailure = [ "notify-failure@%n.service" ];
  };
}
