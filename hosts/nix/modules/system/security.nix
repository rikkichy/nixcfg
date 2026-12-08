{
  security.polkit.extraConfig = ''
    polkit.addRule(function (action, subject) {
      if (subject.user == "ri" && (
            action.id == "org.freedesktop.login1.power-off" ||
            action.id == "org.freedesktop.login1.power-off-multiple-sessions" ||
            action.id == "org.freedesktop.login1.reboot" ||
            action.id == "org.freedesktop.login1.reboot-multiple-sessions" ||
            action.id == "org.freedesktop.login1.suspend" ||
            action.id == "org.freedesktop.login1.suspend-multiple-sessions")) {
        return polkit.Result.YES;
      }
    });
  '';

  security.protectKernelImage = true;

  imports = [ ../../../../common/modules/nixos-yubikey.nix ];
}
