{ lib, pkgs, ... }:

{
  cachyos-eac.enable = true;
  services.epic-eac.enable = true;

  boot.kernelPackages = lib.mkForce (pkgs.cachyosKernels.linuxPackages-cachyos-eac.extend (_: _: {
    inherit (pkgs.linuxPackages) cpupower;
  }));

  boot.loader.systemd-boot.extraInstallCommands = with pkgs; ''
    ca=${cachyosKernels.cachyos-eac-signing-key}/cachyos-eac-ca.der
    db=/sys/firmware/efi/efivars/db-d719b2cb-3d3a-4596-a3bc-dad00e67656f
    enrolled() {
      ${lib.getExe sbctl} list-enrolled-keys --json \
        | ${lib.getExe jq} -e --arg ca "$(${coreutils}/bin/base64 -w0 "$ca")" '.DB | any(.Raw == $ca)' > /dev/null
    }
    if ! enrolled; then
      echo "appending the CachyOS EAC CA to db..."
      ${e2fsprogs}/bin/chattr -i "$db"
      trap '${e2fsprogs}/bin/chattr +i "$db"' EXIT
      ${efitools}/bin/efi-updatevar -a -g "$(${coreutils}/bin/cat /var/lib/sbctl/GUID)" \
        -k /var/lib/sbctl/keys/KEK/KEK.key -c "$ca" db
      ${e2fsprogs}/bin/chattr +i "$db"
      trap - EXIT
      enrolled
    fi
  '';

  environment.systemPackages = [ pkgs.efibootmgr ];
}
