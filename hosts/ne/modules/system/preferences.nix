{ config, lib, pkgs, ... }:

let
  home = config.users.users.rii.home;
  chrome = import ../../../../common/lib/chrome-policies.nix { inherit pkgs; };
  checkProfiles = pkgs.writeText "check-mobileconfig-profiles.py" ''
    import glob
    import os
    import plistlib
    import subprocess
    import sys

    def normalize(value):
        if isinstance(value, bool):
            return int(value)
        if isinstance(value, dict):
            return {k: normalize(v) for k, v in value.items()}
        if isinstance(value, list):
            return [normalize(v) for v in value]
        return value

    def expected_payloads(profile):
        out = {}
        for item in profile.get("PayloadContent") or []:
            pid = item.get("PayloadIdentifier")
            ptype = item.get("PayloadType")
            if ptype == "com.apple.ManagedClient.preferences":
                out[pid] = normalize(item.get("PayloadContent") or {})
            else:
                meta = {"PayloadDisplayName", "PayloadIdentifier", "PayloadType", "PayloadUUID", "PayloadVersion", "PayloadDescription"}
                out[pid] = normalize({k: v for k, v in item.items() if k not in meta})
        return out

    proc = subprocess.run(
        ["/usr/bin/profiles", "show", "-output", "stdout-xml"],
        capture_output=True,
        timeout=15,
    )
    if proc.returncode != 0 or not proc.stdout:
        sys.exit(0)

    installed_raw = plistlib.loads(proc.stdout)
    installed = {}
    for prof in installed_raw.get("_computerlevel") or []:
        ident = prof.get("ProfileIdentifier")
        if not ident:
            continue
        payloads = {}
        for item in prof.get("ProfileItems") or []:
            pid = item.get("PayloadIdentifier")
            ptype = item.get("PayloadType")
            content = item.get("PayloadContent") or {}
            if ptype == "com.apple.ManagedClient.preferences":
                payloads[pid] = normalize(content.get("PayloadContent") or content)
            else:
                payloads[pid] = normalize(content)
        installed[ident] = payloads

    for path in sorted(glob.glob("/etc/nixcfg-*.mobileconfig")):
        with open(path, "rb") as f:
            prof = plistlib.load(f)
        ident = prof.get("PayloadIdentifier")
        if not ident:
            continue
        name = os.path.basename(path)
        if ident not in installed:
            print(
                f"warning: macOS profile {name} ({ident}) is not installed; install {path} in System Settings -> General -> Device Management",
                file=sys.stderr,
            )
            continue
        if installed[ident] != expected_payloads(prof):
            print(
                f"warning: installed macOS profile {name} ({ident}) differs from {path}; reinstall {path} in System Settings -> General -> Device Management",
                file=sys.stderr,
            )
  '';
in
{
  networking.applicationFirewall = {
    enable = true;
    enableStealthMode = true;
  };

  system.defaults = {
    hitoolbox.AppleFnUsageType = "Do Nothing";
    NSGlobalDomain = {
      AppleShowAllExtensions = true;
      AppleInterfaceStyle = "Dark";
      KeyRepeat = 2;
      InitialKeyRepeat = 15;
      NSAutomaticCapitalizationEnabled = false;
      NSAutomaticDashSubstitutionEnabled = false;
      NSAutomaticPeriodSubstitutionEnabled = false;
      NSAutomaticQuoteSubstitutionEnabled = false;
      NSAutomaticSpellingCorrectionEnabled = false;
      NSAutomaticWindowAnimationsEnabled = false;
      NSWindowResizeTime = 0.001;
      NSScrollAnimationEnabled = false;
      NSUseAnimatedFocusRing = false;
    };
    dock = {
      autohide = true;
      autohide-delay = 0.0;
      autohide-time-modifier = 0.0;
      expose-animation-duration = 0.0;
      mineffect = "scale";
      show-recents = false;
      launchanim = false;
      mru-spaces = false;
    };
    universalaccess.reduceMotion = false;
    loginwindow.GuestEnabled = false;
    finder.FXPreferredViewStyle = "Nlsv";
    screencapture.location = "${home}/Pictures";
    WindowManager.EnableTiledWindowMargins = false;
    trackpad = {
      Clicking = false;
      Dragging = false;
      TrackpadThreeFingerDrag = false;
    };
    CustomUserPreferences = {
      "com.apple.finder".DisableAllAnimations = true;
      "com.apple.HIToolbox".AppleEnabledInputSources = [
        {
          InputSourceKind = "Keyboard Layout";
          "KeyboardLayout ID" = 0;
          "KeyboardLayout Name" = "U.S.";
        }
        {
          InputSourceKind = "Keyboard Layout";
          "KeyboardLayout ID" = 19456;
          "KeyboardLayout Name" = "Russian";
        }
        {
          "Bundle ID" = "com.apple.CharacterPaletteIM";
          InputSourceKind = "Non Keyboard Input Method";
        }
        {
          "Bundle ID" = "com.apple.PressAndHold";
          InputSourceKind = "Non Keyboard Input Method";
        }
      ];
      "com.apple.desktopservices" = {
        DSDontWriteNetworkStores = true;
        DSDontWriteUSBStores = true;
      };
      NSGlobalDomain.QLPanelAnimationDuration = 0.0;
      NSGlobalDomain.NSFileViewer = "org.yanex.marta";
      NSGlobalDomain.TSMLanguageIndicatorEnabled = false;
      NSGlobalDomain.AppleIconAppearanceTintColor = "Graphite";
      NSGlobalDomain.AppleAccentColor = 0;
      NSGlobalDomain.AppleMiniaturizeOnDoubleClick = false;
      "com.apple.loginwindow".TALLogoutSavesState = false;
      "com.apple.assistant.support"."Assistant Enabled" = false;
      "com.apple.lookup.shared".LookupSuggestionsDisabled = true;
      "com.apple.CrashReporter".DialogType = "none";
      "org.yanex.marta"."core.launchedBefore" = true;
      "com.google.Chrome" = {
        AutofillAddressEnabled = false;
        AutofillCreditCardEnabled = false;
        SearchSuggestEnabled = false;
      };
      "org.audacityteam.Audacity4" = {
        "application.hasCompletedFirstLaunchSetup" = true;
        "application.welcomeDialogShowOnStartup" = false;
        "application.welcomeDialogLastShownVersion" = "9999";
        "application.checkForUpdate" = false;
        "project.shouldAskSaveLocationType" = false;
        "project.lastUsedSaveLocationType" = 1;
        "importexport.askExportLocationType" = false;
        "trackedit.deleteBehavior" = 1;
        "ui.application.startup.showSplashScreen" = false;
      };
    };
    CustomSystemPreferences = {
      "/Library/Preferences/com.apple.SoftwareUpdate" = {
        AutomaticCheckEnabled = true;
        ConfigDataInstall = true;
        CriticalUpdateInstall = true;
      };
      "/Library/Preferences/com.apple.commerce".AutoUpdate = true;
    };
  };

  environment.etc."nixcfg-chrome-default.mobileconfig".text =
    lib.generators.toPlist { escape = true; } {
      PayloadType = "Configuration";
      PayloadIdentifier = "io.github.rikkichy.nixcfg.chrome-default";
      PayloadUUID = "8175EC6B-D720-4C72-990F-9D61F262EB0E";
      PayloadVersion = 1;
      PayloadDisplayName = "Google Chrome Policies (nixcfg)";
      PayloadScope = "System";
      PayloadRemovalDisallowed = false;
      PayloadContent = [
        {
          PayloadType = "com.apple.ManagedClient.preferences";
          PayloadIdentifier = "io.github.rikkichy.nixcfg.chrome-default.preferences";
          PayloadUUID = "B587DD45-0BF5-4F58-A994-A1E7DF9A89BC";
          PayloadVersion = 1;
          PayloadDisplayName = "Google Chrome policies";
          PayloadContent = {
            "com.google.Chrome".Forced = [
              {
                mcx_preference_settings = chrome.policies // {
                  DefaultBrowserSettingEnabled = true;
                  DefaultSearchProviderEnabled = true;
                  DefaultSearchProviderSearchURL = chrome.searchUrl;
                };
              }
            ];
            "com.google.Chrome.extensions.${chrome.ubolId}".Forced = [
              { mcx_preference_settings = chrome.ubolPolicy; }
            ];
          };
        }
      ];
    };

  environment.etc."nixcfg-apple-intelligence-off.mobileconfig".text =
    let
      identifier = "io.github.rikkichy.nixcfg.apple-intelligence-off";
      managedPreferences = {
        "com.apple.Siri" = {
          StatusMenuVisible = false;
          VoiceTriggerUserEnabled = false;
        };
        "com.apple.MobileSMS".messageSummarizationEnabled = false;
        "group.com.apple.usernoted".summarize_previews = false;
        "group.com.apple.mail" = {
          DisableAutomaticMessageSummarization = true;
          PersonalizedSmartReplies = false;
        };
        "com.apple.spatialphotosrelive".LocallyDisabled = true;
      };
    in
    lib.generators.toPlist { escape = true; } {
      PayloadType = "Configuration";
      PayloadIdentifier = identifier;
      PayloadUUID = "B4F55091-097F-4ED2-807E-6F9BD54DE6CB";
      PayloadVersion = 1;
      PayloadDisplayName = "Apple Intelligence Off (nixcfg)";
      PayloadScope = "System";
      PayloadRemovalDisallowed = false;
      PayloadContent = [
        {
          PayloadType = "com.apple.applicationaccess";
          PayloadIdentifier = "${identifier}.restrictions";
          PayloadUUID = "D1C8E838-6F01-49B2-9223-11762C88EAC8";
          PayloadVersion = 1;
          PayloadDisplayName = "Apple Intelligence restrictions";
          allowAssistant = false;
          allowExternalIntelligenceIntegrations = false;
          allowExternalIntelligenceIntegrationsSignIn = false;
          allowGenmoji = false;
          allowImagePlayground = false;
          allowMailSmartReplies = false;
          allowMailSummary = false;
          allowNotesTranscriptionSummary = false;
          allowSafariSummary = false;
          allowWritingTools = false;
        }
        {
          PayloadType = "com.apple.ManagedClient.preferences";
          PayloadIdentifier = "${identifier}.preferences";
          PayloadUUID = "BC3CF256-1397-47FD-81B0-5F6A7394136E";
          PayloadVersion = 1;
          PayloadDisplayName = "Apple Intelligence preferences";
          PayloadContent = builtins.mapAttrs (_: settings: {
            Forced = [ { mcx_preference_settings = settings; } ];
          }) managedPreferences;
        }
      ];
    };

  launchd.daemons.limit-maxfiles.serviceConfig = {
    ProgramArguments = [
      "/bin/launchctl"
      "limit"
      "maxfiles"
      "65536"
      "unlimited"
    ];
    RunAtLoad = true;
  };

  system.activationScripts.power.text = lib.mkAfter ''
    /usr/bin/pmset -b displaysleep 3 sleep 5 disksleep 10 powernap 0 powermode 0
    /usr/bin/pmset -c displaysleep 3 sleep 10 disksleep 10 powermode 2
  '';

  system.activationScripts.postActivation.text = lib.mkAfter ''
    /usr/bin/python3 ${checkProfiles} || true
  '';
}
