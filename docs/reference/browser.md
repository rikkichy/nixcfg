# Browser Reference

Sources: `hosts/nix/modules/system/applications.nix` (`programs.chromium`), `hosts/nix/modules/home/applications.nix`, `hosts/ne/home.nix`, `hosts/ne/modules/system/preferences.nix`, `common/modules/chrome-profile.nix`.

## Policy ownership and macOS vs Linux split

- Both `nix` and `ne` install `pkgs.google-chrome`. On `nix`, `programs.chromium` installs no browser — it writes managed policy JSON to `/etc/opt/chrome/policies/managed/` (mandatory). On `ne`, `preferences.nix` writes `com.google.Chrome` user defaults (recommended only) plus `/etc/nixcfg-chrome-default.mobileconfig` for mandatory `DefaultBrowserSettingEnabled`. Verify via `chrome://policy`.
- Desktop-only mandatory policies (Chrome ignores these at recommended level on macOS):
  - `AutofillSettings` blocks payment methods while leaving `AutofillAddressEnabled` off (keeping general form autocomplete); macOS uses user-overridable `AutofillAddressEnabled`/`AutofillCreditCardEnabled`.
  - `SavingBrowserHistoryDisabled` (also disables tab sync); on macOS, only seeded profiles disable history.
  - `RemoteDebuggingAllowed = false` (applies even to disposable profiles).
  - `Default{WebUsb,Serial,WebHid,WebBluetooth}GuardSetting = 2` with WebHID exception for `https://wootility.io`.
  - `ExtensionSettings."*"` blocks all extensions except uBlock Origin Lite (`ddkjiahejlhfcafbddmgiahcphecmpfh`, `normal_installed` + `3rdparty` managed storage `defaultFiltering = "complete"`, `annoyances-*`, `rus-0`, `rus-1`) and Bitwarden (`nngceckbapebfimnlniiiahkandclblb`, `allowed`). On macOS, the profile seed drops `External Extensions/<id>.json` (user enables once and configures rulesets in dashboard).
  - `NewTabPageLocation` serves a Nix-store solid-black HTML page.

## Profile seed (`common/modules/chrome-profile.nix`)

- Copies `Default` profile + `Local State` atomically (`<dir>.nix-seed` → rename) **only when the Chrome data directory does not exist** (`~/.config/google-chrome` on Linux, `~/Library/Application Support/Google/Chrome` on macOS). Never modifies existing profiles or seeds Widevine.
- Notable seeded keys (all user-changeable in Settings except `history.saving_disabled`, which has no UI toggle):
  - `ntp.shortcust_visible` (Chrome's intentional typo), `in_product_help.ntp_promos.disabled`, `vertical_tabs.enabled`, `https_only_mode_enabled = true`, `safebrowsing.enabled = false`, `profile.cookie_controls_mode = 1`, `webrtc.ip_handling_policy = "default_public_interface_only"`.
  - `browser.enabled_labs_experiments` in `Local State` enables `strict-origin-isolation` and `origin-keyed-processes-by-default` (verify in `chrome://version`). DNS over HTTPS stays default (desktop uses Mihomo).

## Window/launcher behavior

- `StartupWMClass` maps running-window icons; `Icon=` maps launcher icons. Measure the actual window class before editing.
- Chrome and GTK `GApplication` apps are single-instance (a second bare launch hands off to the running instance and exits immediately; use `--new-window` when binding a spawn key). Use disposable `--user-data-dir` for previews.
