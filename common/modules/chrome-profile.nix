{
  config,
  lib,
  pkgs,
  ...
}:

let
  dataDir =
    if pkgs.stdenv.hostPlatform.isDarwin then
      "${config.home.homeDirectory}/Library/Application Support/Google/Chrome"
    else
      "${config.xdg.configHome}/google-chrome";

  localState = {
    profile.info_cache.Default = {
      name = "Default";
      is_using_default_name = false;
    };
    performance_tuning = {
      intervention_notification.enabled = false;
      high_efficiency_mode.state = 0;
      battery_saver_mode.state = 0;
    };
    browser = {
      last_whats_new_version = 9999;
      enabled_labs_experiments = [
        "strict-origin-isolation@1"
        "origin-keyed-processes-by-default@1"
      ];
    };
    user_experience_metrics.reporting_enabled = false;
    optimization_guide.on_device_foundational_model_user_settings = false;
  };

  preferences = {
    profile = {
      name = "Default";
      using_default_name = false;
      default_content_setting_values = {
        notifications = 2;
        media_stream_mic = 2;
        media_stream_camera = 2;
        geolocation = 2;
        sensors = 2;
        background_sync = 2;
        payment_handler = 2;
        usb_guard = 2;
        serial_guard = 2;
        hid_guard = 2;
        bluetooth_guard = 2;
      };
      cookie_controls_mode = 1;
    };
    enable_a_ping = false;
    media_router.enable_media_router = false;
    privacy_sandbox.m1 = {
      topics_enabled = false;
      fledge_enabled = false;
      ad_measurement_enabled = false;
    };
    webrtc.ip_handling_policy = "default_public_interface_only";
    net.network_prediction_options = 3;
    vertical_tabs.enabled = true;
    browser = {
      session_restore_infobar_times_shown = 9999;
      enable_spellchecking = false;
    };
    credentials_enable_service = false;
    credentials_enable_autosignin = false;
    translate.enabled = false;
    history.saving_disabled = true;
    safebrowsing = {
      enabled = false;
      enhanced = false;
    };
    https_only_mode_enabled = true;
    https_first_balanced_mode_enabled = false;
    ntp.shortcust_visible = false;
    in_product_help.ntp_promos.disabled = true;
  };

  seed = pkgs.runCommand "chrome-profile-seed" { } (
    ''
      mkdir -p "$out/Default"
      cp ${pkgs.writeText "local-state.json" (builtins.toJSON localState)} "$out/Local State"
      cp ${pkgs.writeText "preferences.json" (builtins.toJSON preferences)} "$out/Default/Preferences"
      touch "$out/First Run"
    ''
    + lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
      mkdir -p "$out/External Extensions"
      echo '{"external_update_url":"https://clients2.google.com/service/update2/crx"}' \
        > "$out/External Extensions/ddkjiahejlhfcafbddmgiahcphecmpfh.json"
    ''
  );
in
{
  home.activation.chromeProfile = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    dir=${lib.escapeShellArg dataDir}
    if [ ! -e "$dir" ]; then
      run rm -rf "$dir.nix-seed"
      run mkdir -p "$(dirname "$dir")"
      run cp -R ${seed} "$dir.nix-seed"
      run chmod -R u+w,go-rwx "$dir.nix-seed"
      run mv "$dir.nix-seed" "$dir"
    fi
  '';
}
