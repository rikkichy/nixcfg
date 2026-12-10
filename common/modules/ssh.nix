{ lib, ... }:

let
  serverCommon = {
    HostKeyAlias = "srv";
    AddressFamily = "inet";
    User = "ri";
    IdentityFile = "~/.ssh/nixos-server";
    IdentitiesOnly = true;
    AddKeysToAgent = true;
    ForwardAgent = true;
  };
in
{
  services.ssh-agent.enable = true;

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      "*" = {
        ServerAliveInterval = 30;
        ServerAliveCountMax = 3;
        HashKnownHosts = true;
        ControlMaster = "auto";
        ControlPath = "~/.ssh/cm-%C";
        ControlPersist = "no";
      };
      "r1" = {
        HostName = "r1.local";
        User = "root";
        IdentityFile = "~/.ssh/r1";
        IdentitiesOnly = true;
        SetEnv = { TERM = "xterm-256color"; };
      };
      "r2" = {
        HostName = "r2.local";
        User = "root";
        IdentityFile = "~/.ssh/r2";
        IdentitiesOnly = true;
        SetEnv = { TERM = "xterm-256color"; };
      };
      "srv" = serverCommon // {
        HostName = "100.64.0.1";
      };
      "srv-local" = serverCommon // {
        HostName = "nixos-server.local";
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
