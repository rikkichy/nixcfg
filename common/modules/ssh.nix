{ lib, ... }:

{
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      "r1" = {
        HostName = "r1.local";
        User = "root";
        IdentityFile = "~/.ssh/r1";
        IdentitiesOnly = true;
      };
      "r2" = {
        HostName = "r2.local";
        User = "root";
        IdentityFile = "~/.ssh/r2";
        IdentitiesOnly = true;
      };
      "nixos-server" = {
        HostName = "nixos-server.local";
        AddressFamily = "inet";
        User = "ri";
        IdentityFile = "~/.ssh/nixos-server";
        IdentitiesOnly = true;
        ForwardAgent = true;
      };
    };
  };

  home.activation.sshPermissions = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ -d "$HOME/.ssh" ]; then
      run chmod 700 "$HOME/.ssh"
    fi
    for key in "$HOME/.ssh/nixos-server" "$HOME/.ssh/r1" "$HOME/.ssh/r2"; do
      if [ -f "$key" ]; then
        run chmod 600 "$key"
      fi
    done
  '';
}
