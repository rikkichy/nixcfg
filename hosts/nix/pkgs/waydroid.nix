{ fetchurl, fetchzip, linkFarm, runCommand, waydroidNvidia }:

let
  version = "0.4.0";
  tag = "v${version}";
  releaseBase = "https://github.com/Shiro836/waydroid-nvidia/releases/download/${tag}";
  source = fetchzip {
    url = "https://github.com/supremegamers/vendor_google_proprietary_ndk_translation-prebuilt/archive/68734c52556d3d7a6db34c603dd9276915c29f2f.tar.gz";
    hash = "sha256-hYpCOuyL/XkjONU7KfE6CU+14jbSzp9JBc8NmET6jXw=";
  };
  armTranslation = runCommand "waydroid-arm-translation-android13" { } ''
    mkdir -p "$out/system"
    cp -a ${source}/prebuilts/. "$out/system/"
  '';
  properties = [
    "ro.product.cpu.abilist=x86_64,x86,arm64-v8a,armeabi-v7a,armeabi"
    "ro.product.cpu.abilist32=x86,armeabi-v7a,armeabi"
    "ro.product.cpu.abilist64=x86_64,arm64-v8a"
    "ro.dalvik.vm.native.bridge=libndk_translation.so"
    "ro.enable.native.bridge.exec=1"
    "ro.vendor.enable.native.bridge.exec=1"
    "ro.vendor.enable.native.bridge.exec64=1"
    "ro.ndk_translation.version=0.2.3"
    "ro.dalvik.vm.isa.arm=x86"
    "ro.dalvik.vm.isa.arm64=x86_64"
  ];
  guestNvidia = waydroidNvidia.guest-nvidia.overrideAttrs (_: {
    inherit version;
    src = fetchurl {
      name = "waydroid-nvidia-guest-android-x86_64-${tag}.tar.zst";
      url = "${releaseBase}/waydroid-nvidia-guest-android-x86_64-${tag}.tar.zst";
      hash = "sha256-bCVG7xCwjd+yuX7hNKCLryDwYANVC3jnDW0haUxPuwM=";
    };
  });
  guestPrebuiltsNvidia = waydroidNvidia.guest-prebuilts-nvidia.overrideAttrs (_: {
    inherit version;
    src = fetchurl {
      name = "waydroid-nvidia-guest-prebuilts-${tag}.tar.zst";
      url = "${releaseBase}/waydroid-nvidia-guest-prebuilts-${tag}.tar.zst";
      hash = "sha256-r82Hjf4X+CIgWqGAOke3HhmCcfnb7Ep8fpF6xWt0YpA=";
    };
  });
  nativeBundleNvidia = fetchurl {
    name = "waydroid-nvidia-native-x86_64-${tag}.tar.zst";
    url = "${releaseBase}/waydroid-nvidia-native-x86_64-${tag}.tar.zst";
    hash = "sha256-tu5QPHdRjicjJY8MuchZooH3CCyuVZrcygHMYDl0xIo=";
  };
  vendorImageNvidia = linkFarm "waydroid-nvidia-vendor-x86_64-${tag}" [
    {
      name = "waydroid-nvidia-vendor-x86_64-${tag}.zip";
      path = fetchurl {
        name = "waydroid-nvidia-vendor-x86_64-${tag}.zip";
        url = "${releaseBase}/waydroid-nvidia-vendor-x86_64-${tag}.zip";
        hash = "sha256-xImZXA8Hn0ICVxzMeROQlTYWG4DIB8GXI5QKCSCo5W0=";
      };
    }
    {
      name = "waydroid-nvidia-vendor-ota-${tag}.json";
      path = fetchurl {
        name = "waydroid-nvidia-vendor-ota-${tag}.json";
        url = "${releaseBase}/waydroid-nvidia-vendor-ota-${tag}.json";
        hash = "sha256-JMKh5swRmHoqmsxxb2psBp0DmbJMZPJapdKXzcBlXXk=";
      };
    }
  ];
in
(waydroidNvidia.waydroid-nvidia-full.override {
  virglrenderer-nvidia = waydroidNvidia.virglrenderer-nvidia.overrideAttrs (_: {
    inherit version;
    __intentionallyOverridingVersion = true;
  });
  waydroid-nvidia = waydroidNvidia.waydroid-nvidia.overrideAttrs (old: {
    inherit version;
    __intentionallyOverridingVersion = true;
    postPatch = (old.postPatch or "") + ''
      substituteInPlace tools/helpers/images.py \
        --replace-fail 'helpers.mount.mount_overlay(args, [tools.config.defaults["overlay"],' \
          'helpers.mount.mount_overlay(args, ["${armTranslation}", tools.config.defaults["overlay"],' \
        --replace-fail '        for prop in props:' \
          '        for prop in props + ${builtins.toJSON properties}:'
    '';
  });
  guest-nvidia = guestNvidia;
  guest-prebuilts-nvidia = guestPrebuiltsNvidia;
  native-bundle-nvidia = nativeBundleNvidia;
  vendor-image-nvidia = vendorImageNvidia;
}).overrideAttrs (old: {
  inherit version;
  installPhase = builtins.replaceStrings
    [ "v0.2.0" "  'ExecStartPre=' \\\n" ]
    [ tag "" ]
    old.installPhase;
  postFixup = builtins.replaceStrings [ "v0.2.0" ] [ tag ] old.postFixup;
})
