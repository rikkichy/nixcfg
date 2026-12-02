{ lib, stdenvNoCC, fetchurl, zstd }:

let
  kernelVersion = "7.3.5";
  release = "${kernelVersion}-2";
  modDirVersion = "${release}-cachyos-eac";
  kernelConfig = { MODULES = "y"; IP_NF_MATCH_RPFILTER = "m"; };
  configValue = option: kernelConfig.${option}
    or (throw "CONFIG_${option} of linux-cachyos-eac is not recorded in hosts/nix/pkgs/cachyos-eac.nix");

  fetchPackage = name: hash: fetchurl {
    url = "https://mirror.cachyos.org/repo/x86_64/cachyos/${name}.pkg.tar.zst";
    inherit hash;
  };

  unpack = { pname, version, src, installPhase, passthru ? _: { } }:
    stdenvNoCC.mkDerivation (finalAttrs: {
      inherit pname version src installPhase;
      passthru = passthru finalAttrs;
      nativeBuildInputs = [ zstd ];
      unpackPhase = "tar --zstd -xf $src usr";
      dontConfigure = true;
      dontBuild = true;
      dontFixup = true;
      meta = {
        platforms = [ "x86_64-linux" ];
        sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      };
    });
in
{
  kernel = lib.makeOverridable
    ({ features ? { }, kernelPatches ? [ ], randstructSeed ? "" }:
      lib.throwIf (kernelPatches != [ ] || randstructSeed != "")
        "linux-cachyos-eac is signed by CachyOS and cannot be patched or rebuilt"
        (unpack {
          pname = "linux-cachyos-eac";
          version = kernelVersion;
          src = fetchPackage "linux-cachyos-eac-${release}-x86_64"
            "sha256-i5PoJSXsbmdX1rHY+yLGG0cJ+7YjmuqZEX6d+ZIHi/k=";
          installPhase = ''
            modules=usr/lib/modules/${modDirVersion}
            install -Dm644 $modules/vmlinuz $out/bzImage
            setup=$(od -An -tu1 -j497 -N1 $out/bzImage)
            offset=$(od -An -tu4 -j584 -N4 $out/bzImage)
            length=$(od -An -tu4 -j588 -N4 $out/bzImage)
            dd if=$out/bzImage iflag=skip_bytes,count_bytes skip=$(( (setup + 1) * 512 + offset )) \
              count=$(( length - 4 )) status=none | zstd -dq > vmlinux
            start=$(grep -aboF IKCFG_ST vmlinux | cut -d: -f1)
            end=$(grep -aboF IKCFG_ED vmlinux | cut -d: -f1)
            dd if=vmlinux iflag=skip_bytes,count_bytes skip=$(( start + 8 )) \
              count=$(( end - start - 8 )) status=none | gzip -d > $out/config
            rm $modules/vmlinuz $modules/pkgbase
            touch $modules/modules.cer
            mkdir -p $out/lib/modules
            cp -r $modules $out/lib/modules/
          '';
          passthru = finalAttrs: {
            inherit modDirVersion;
            configfile = "${finalAttrs.finalPackage}/config";
            features = { efiBootStub = true; ia32Emulation = true; } // features;
            kernelAtLeast = lib.versionAtLeast kernelVersion;
            kernelOlder = lib.versionOlder kernelVersion;
            isLTS = false;
            target = "bzImage";
            buildDTBs = false;
            config = {
              getValue = configValue;
              isSet = option: configValue option != null;
              isYes = option: configValue option == "y";
              isNo = option: configValue option == "n";
              isModule = option: configValue option == "m";
              isEnabled = option: lib.elem (configValue option) [ "y" "m" ];
              isDisabled = option: !(lib.elem (configValue option) [ "y" "m" ]);
            };
            isZen = false;
          };
        }))
    { };

  nvidiaOpen = unpack {
    pname = "linux-cachyos-eac-nvidia-open";
    version = "620.73.04";
    src = fetchPackage "linux-cachyos-eac-nvidia-open-${release}-x86_64"
      "sha256-HiU8372EjQTFLmm78gefNkCI6oF5v3FtxU/+POnTZb4=";
    installPhase = ''
      mkdir -p $out/lib/modules
      cp -r usr/lib/modules/${modDirVersion} $out/lib/modules/
      for module in $out/lib/modules/${modDirVersion}/extramodules/*.ko.zst; do
        touch "''${module%.zst}.cer"
      done
    '';
  };

  systemdBoot = unpack {
    pname = "systemd-boot-cachyos-signed";
    version = "262.2";
    src = fetchPackage "systemd-boot-cachyos-signed-262.2_1-1-x86_64"
      "sha256-VVOov5qZydkkFEFOmRT7A1YIrr8AnDea8NNnJXqt/KY=";
    installPhase = ''
      install -Dm644 usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed $out/systemd-bootx64.efi
    '';
  };

  ca = unpack {
    pname = "cachyos-eac-signing-key";
    version = "1-2";
    src = fetchPackage "cachyos-eac-signing-key-1-2-any"
      "sha256-qnr47+0KwggYoPxCMiFQckI3arqzJJusQVJN3ztLxI0=";
    installPhase = ''
      install -Dm644 -t $out/share/cachyos-eac usr/share/cachyos-eac/cachyos-eac-ca.der
    '';
  };
}
