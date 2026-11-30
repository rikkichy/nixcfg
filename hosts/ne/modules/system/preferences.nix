{ config, lib, ... }:

let
  home = config.users.users.rii.home;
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
    CustomSystemPreferences."com.apple.SoftwareUpdate".CriticalUpdateInstall = true;
  };

  environment.etc."nixcfg-chrome-default.mobileconfig".text =
    lib.generators.toPlist { escape = true; } {
      PayloadType = "Configuration";
      PayloadIdentifier = "io.github.rikkichy.nixcfg.chrome-default";
      PayloadUUID = "8175EC6B-D720-4C72-990F-9D61F262EB0E";
      PayloadVersion = 1;
      PayloadDisplayName = "Chrome Default Browser (nixcfg)";
      PayloadScope = "System";
      PayloadRemovalDisallowed = false;
      PayloadContent = [
        {
          PayloadType = "com.apple.ManagedClient.preferences";
          PayloadIdentifier = "io.github.rikkichy.nixcfg.chrome-default.preferences";
          PayloadUUID = "B587DD45-0BF5-4F58-A994-A1E7DF9A89BC";
          PayloadVersion = 1;
          PayloadDisplayName = "Google Chrome default browser policy";
          PayloadContent."com.google.Chrome".Forced = [
            { mcx_preference_settings.DefaultBrowserSettingEnabled = true; }
          ];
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
        "com.apple.MobileAsset" = lib.genAttrs (
          map (asset: "DownloadServerBaseURLOverride-com.apple.MobileAsset.UAF.${asset}") [
            "FM.GenerativeModels"
            "FM.Visual"
            "Photos.MagicCleanup"
            "Photos.SpatialPhotosRelive"
          ]
        ) (_: "https://127.0.0.1:9/");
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
          PayloadDisplayName = "Apple Intelligence preferences and model downloads";
          PayloadContent = builtins.mapAttrs (_: settings: {
            Forced = [ { mcx_preference_settings = settings; } ];
          }) managedPreferences;
        }
      ];
    };

  system.activationScripts.power.text = lib.mkAfter ''
    /usr/bin/pmset -b displaysleep 3 sleep 1 disksleep 10 powermode 0
    /usr/bin/pmset -c displaysleep 3 sleep 1 disksleep 10 powermode 2
  '';
}
