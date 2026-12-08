{ config, pkgs, ... }:
let
  yubikeyTool = pkgs.callPackage ../pkgs/yubikey-tool.nix {
    luksDevice = config.boot.initrd.luks.devices.cryptroot.device;
    hostName = config.networking.hostName;
    userName = config.users.users.ri.name;
    u2fFile = if (config.preservation.enable or false) then "/persist/etc/u2f-mappings" else "/etc/u2f-mappings";
  };
in
{
  services.udev.packages = [
    (pkgs.writeTextDir "lib/udev/rules.d/69-yubikey.rules" ''
      ACTION!="add|change", GOTO="yubico_end"

      ATTRS{idVendor}=="1050", ATTRS{idProduct}=="0010|0110|0111|0114|0116|0401|0403|0405|0407|0410", \
          ENV{ID_SECURITY_TOKEN}="1"

      LABEL="yubico_end"
    '')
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

  environment.systemPackages = with pkgs; [
    pam_u2f
    yubikey-manager
    age-plugin-yubikey
    yubikeyTool
  ];

  boot.initrd.systemd.fido2.enable = true;
  boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = [
    "fido2-device=auto"
    "token-timeout=10s"
  ];

  security.sudo-rs = {
    enable = true;
    wheelNeedsPassword = true;
  };
  security.pam.u2f.settings = {
    authfile = "/etc/u2f-mappings";
    origin = "pam://${config.networking.hostName}";
    appid = "pam://${config.networking.hostName}";
    userpresence = 1;
    pinverification = 0;
    userverification = 0;
    cue = true;
  };
  security.pam.services.sudo.u2f = {
    enable = true;
    control = "sufficient";
  };
  security.pam.services.sudo-i.u2f = {
    enable = true;
    control = "sufficient";
  };
}
