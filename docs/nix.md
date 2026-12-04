# nix — NixOS

[Installation](install.md) · [Security and recovery](nix-security.md) · [Networking](nix-networking.md) · [Shared operations](shared.md)

Ryzen 9950X3D / RTX 3090 / LUKS / Hyprland + Quickshell, user `ri`.
Source paths below are relative to `/etc/nixos`. Run repository commands there
unless an installation step specifies otherwise.

Recovery: [disk unlock](nix-security.md#touch-only-disk-unlock),
[boot menu](nix-security.md#limine-boot-menu-recovery),
[sudo fallback](nix-security.md#touch-only-sudo-with-password-fallback),
[subscription recovery](nix-security.md#subscription-recovery-and-retained-identities),
and [existing-system manual recovery](install.md#manual-installation--recovery-reference).

## Contents

- [Installation](#installation)
- [Rebuilds and desktop tools](#rebuilds-and-desktop-tools)
- [TCL 27X3B display](#tcl-27x3b-display)
- [osu!lazer](#osulazer)
- [Fortnite and Easy Anti-Cheat](#fortnite-and-easy-anti-cheat)
- [Desktop hardware performance](#desktop-hardware-performance)
- [Console login](#console-login)
- [Printing](#printing)
- [Notes and passwords](#notes-and-passwords)
- [Wallpapers and colours](#wallpapers-and-colours)
- [Theme ownership rules](#two-rules-that-are-easy-to-break)
- [Expressive desktop shell](#expressive-desktop-shell)
- [VPN and Telegram proxy](nix-networking.md)
- [Security and private provisioning](nix-security.md)
- [RGB lighting](#rgb-lighting)
- [Updates and prebuilt systems](#updates-and-prebuilt-systems)

## Installation

Use the [interactive Linux installer](install.md#interactive-linux-installer)
for the normal installation path. It guides host/disk selection, generates the
hardware configuration, sets recovery passwords and offers separately approved
YubiKey enrollment. It leaves an `ri`-owned Git checkout for normal maintenance.
Use [checkout adoption](install.md#adopt-the-installed-snapshot) only to
recover an installed configuration that has no Git metadata.
The [manual alternative](install.md#manual-installation--recovery-reference)
is desktop-only. Fresh-install disk erasure is never an existing-system recovery step.


## Rebuilds and desktop tools

After separate activation approval, apply configuration changes with
`nh os switch --no-rom --no-update-lock-file`. See [shared rebuild behavior](shared.md#rebuild-commands)
for checkout selection, environment precedence and elevation.
`--no-rom` selects native Nix output, independent of the selected kernel.
META+ALT exposes three Nix commands in held terminals:
- **Switch** (`nh os switch`)
- **Update** (`nh os switch --update`; update all inputs, rebuild and switch)
- **Clean** (`nh clean all`)
Both rebuild entries use nh's default progress display.

The live `~/.config/hypr` symlink targets `hosts/nix/dotfiles/ricing/hypr/`.
If it points elsewhere, switch the host configuration before reloading Hyprland.
Keep the locally generated `scheme/current.lua` and `hyprtoolkit.conf` in that
directory. Git ignores them, and they must remain writable. `hyprtoolkit.conf`
themes hyprtoolkit clients such as the xdph screen-share picker. Its font and
rounding mirror Quickshell's `Theme.qml`; change both together.

Screen sharing defaults to allowing restore tokens through `hypr/xdph.conf`.
The first screen/window selection remains interactive. Applications that save and
reuse the token can restore that selection without another picker.
After updating the checkout, log out and back in to restart the portal.
The Hyprland portal restarts with PipeWire, so a rebuild that restarts PipeWire
does not leave screen sharing on a dead stream connection.

Previous/next workspace keys and Super+scroll cycle existing workspaces on the
current monitor. Closing or moving the last window off an active numbered
workspace selects the nearest occupied numbered workspace on that monitor
(lower number wins ties). Explicit empty-workspace selection remains available;
an open special workspace or no occupied destination prevents automatic switching.

Compositor motion lives in `hosts/nix/dotfiles/ricing/hypr/hyprland/animations.lua`.
Windows spring open from 80% size and shrink to 92% on a 140ms exit.
Dragging a window adds a subtle wobble, tuned in `hyprland/decoration.lua`.
The default corner radius is 20px; window-specific rounding rules take precedence.
Ordinary workspaces page vertically with a more heavily damped spring. Special
workspaces fade and rise from below over 170ms, then fade and drop back over
120ms. Both directions travel 6% of the screen height.
Opacity uses non-bouncing curves. Existing shell reduced-motion layer rules
remain unchanged.

Special-workspace windows become 25% transparent (75% opacity) when their
monitor's active numbered workspace contains a fullscreen app. Maximized apps,
named workspaces and fullscreen apps on other monitors do not trigger it.
`hyprland/rules.lua` maintains a conditional tag through native compositor events;
removing the tag restores the normal opacity rules, including after fullscreen
exit, window moves and workspace switches. This applies to focused, unfocused
and fullscreen windows inside the special workspace. Hyprland blur is disabled
globally, including for popups and input methods. The opacity rule does not change dimming.

Window opening adapts [Material 3 Expressive fast spatial spring tokens](https://raw.githubusercontent.com/androidx/androidx/androidx-main/compose/material3/material3/src/commonMain/kotlin/androidx/compose/material3/tokens/ExpressiveMotionTokens.kt).
The [Hyprland reference](reference/hyprland.md#lua-and-monitor-pitfalls) records
the conversion from Material's damping ratio to Hyprland's `damping` coefficient.
Tune stiffness for spring responsiveness and damping ratio for bounce.

Wallpaper, animated wallpaper, color picker, emoji, blue-light filter, VPN and session tools
are available through META+ALT.
Short commands such as `wpp`, `awpp` and `vpnp` remain searchable there.
Bare META toggles the apps-only Material 3 Expressive grid in Quickshell.
**META + ALT** opens the same Expressive launcher in Settings mode, including
native desktop actions. Both modes open with an empty search field above a
scrollable grid sized for three rows, or fewer on short screens.
Press the same chord again to dismiss it; META switches back to applications.
Tools and desktop actions stay hidden from the main app grid.
**Color picker** runs Hyprpicker and copies the selected color to the clipboard.
Settings labels the maintenance tools **Switch**, **Update** and **Clean**.
Activating **Reboot** or **Shutdown** requests that action immediately, without
a second chooser or confirmation.

Hyprland has no global audio or media hotkeys. Use the sound panel (**META + K**)
or application controls. Manual window resizing uses **META + right mouse drag**
only. **META + ALT + \\** remains the picture-in-picture shortcut.

**META + D** toggles the communication workspace and starts Discord if it has
no window. Telegram shares the workspace when launched separately.
Discord loads its desktop core and native modules from its Nix package.
Update it through Nix rather than resetting the user profile or installing modules manually.
This workspace alone uses the master layout.
Discord occupies approximately 81% of the width on the left, and Telegram occupies 19% on the right. Both windows are full-height.
Opening either app restores this arrangement. Toggling the workspace preserves
manual resizing. Other workspaces retain dwindle.
Telegram activation requests do not steal focus or reveal its workspace.
Use **META + D** to reveal it. Notification clicks that request application
activation follow the same focus policy.

Google Chrome (`pkgs.google-chrome`) is the default browser for the browser shortcut,
HTML files and web links. Its profile remains application-owned under
`~/.config/google-chrome` after the one-time [profile seed](reference/browser.md#profile-seed),
which applies only when that directory is absent. No extensions are force-installed.
Normal new tabs use a Nix-store HTML page with a solid black (`#000`) background,
enforced by `NewTabPageLocation` in the managed policies. Address-bar
search remains available. The page and policy are declared in
`hosts/nix/modules/system/applications.nix`.
After activating the configuration, restart Chrome; `chrome://policy` shows
the loaded policies. Verify the browser shortcut, web-link defaults and new-tab
page in the desktop session. Incognito windows retain Chrome's own new-tab page.
An earlier `~/.config/chromium` profile is not used or removed by this configuration.

Strata is available from the apps grid after activation. Update the desktop app
through its [Nix package](../hosts/nix/pkgs/strata.nix), not the in-app desktop
updater. On first launch, use **Download** to install the signed NVIDIA engine,
then select a model and its storage folder. Engine and model downloads are
managed by Strata, not by NixOS activation.

Open **OpenBot** from the apps grid after activation. To use the headless server,
sign in with the same account and select `nixos-server` from the server list.
Update the desktop app through Nix. The [desktop package](../hosts/nix/pkgs/openbot.nix)
wraps the upstream prebuilt AppImage, disables application analytics, and keeps
Electron sandboxing enabled. It is not a published cache target.

**META + E** opens Thunar, the default folder handler. Tumbler provides
thumbnails, and xfconf stores its preferences. File Roller and Catfish remain
available as standalone applications.

OBS Studio is built with CUDA support and uses the NixOS virtual-camera
integration: `v4l2loopback` provides
`/dev/video1` as **OBS Cam**, with exclusive capture capabilities for browser
compatibility. The `ri` user belongs to `video` for camera-device access.
This permits access to other video devices too. After separately approved
activation, start a fresh login session for group membership. A separately
approved reboot loads the configured module with the matching kernel.
In OBS, select **Start Virtual Camera**, then choose **OBS Cam** in the receiving app.

VTube Studio and Shoost share `steam_app_1325860` when launched in the VTube Studio
Proton prefix. VBridger uses `steam_app_1898830`. Hyprland's `hyprland/rules.lua`
enables `render_unfocused` for both classes so hidden windows keep receiving
render callbacks. `hyprland/misc.lua` sets their shared limit to 60 FPS. Application and
Spout/OBS frame-rate settings remain independent.

### Filen sync

The `filen-sync` user service runs the pairs declared in
[`applications.nix`](../hosts/nix/modules/home/applications.nix). Before the
first switch from the old CLI, run `systemctl --user stop filen-sync` and follow
the [shared cutover procedure](reference/packages.md#cut-over-from-the-typescript-cli).
Run the login and plan steps as `ri` in the graphical session, from
`$XDG_CONFIG_HOME/filen-cli` (`~/.config/filen-cli` by default).

After approving the plan and creating the enable marker there, run
`systemctl --user start filen-sync`. Check `journalctl --user -u filen-sync`
for the first pass. To pause after removing the marker, run
`systemctl --user stop filen-sync`.

### Desktop audio

`hosts/nix/modules/system/audio.nix` owns the desktop's PipeWire and WirePlumber policy.
The Solid State Logic SSL 2+ MkII is class-compliant and needs no helper service or vendor client.
WirePlumber uses the **Analog Surround 2.1 Output + Analog Surround 7.1 Input**
ACP profile, not Pro Audio. UCM stays disabled because the pinned `alsa-ucm-conf`
misidentifies the 2+ Mk II and rejects its channel counts (fixed upstream in
`4367278`). Leave osu!'s output on **Default**:
selecting the USB hardware entry directly bypasses PipeWire and can block
other apps from using the interface.

#### Wave DX setup

1. Connect the Wave DX by XLR to rear **Input 1**. Leave **+48V** and **LINE**
   off. Start with **4K** and the high-pass filter off; try the filter only if
   you hear low rumble or desk vibration.
2. Speak into the end grille from **8–12 cm**. Set the SSL's **GAIN 1** so normal
   speech regularly reaches the third green LED and loud peaks only occasionally
   reach amber. Back off if the red LED lights. Set gain here, not with a
   software boost; the SSL has enough gain for the Wave DX without a booster.
3. Use **PHONES A** for monitoring. Keep **STEREO** off and turn **MIX** slightly
   toward **INPUT** to hear yourself directly. Turn it back to **USB** for
   Discord's Mic Test so you hear the test return, not the direct mic signal.

See the [Wave DX placement guide](https://help.elgato.com/hc/en-us/articles/9511868579085-Elgato-Wave-DX-How-to-get-the-Best-Sound)
and [SSL controls guide](https://support.solidstatelogic.com/hc/en-gb/articles/20859917333789-SSL-2-MKII-User-Guide).

PipeWire does not apply a headphone EQ, noise suppression, or a microphone gate.
In Discord, select **SSL Mic (Input 1)** explicitly. This mono source passes
only the physical input 1, without effects. Do not select the raw **Analog
Surround 7.1** input for voice chat: it also carries the interface's playback
loopback channels. Keep playback on the **SSL 2+ Mk II** output.
WirePlumber pins the internal capture stream to the SSL's first input, even
when a mixer requests a stream move. The mic-only source stays available but
silent while the SSL is disconnected and never falls back to another input.

With headphones and a quiet room, start with **Voice Activity** and automatic
input sensitivity. Leave [Krisp](https://support.discord.com/hc/en-us/articles/360040843952-Krisp-FAQ)
off unless background noise is audible to others. If quiet words are cut off,
check the activation threshold before raising gain.

If Mic Test is silent, inspect the route while the test is running:

```fish
wpctl status; pw-link -l | grep -F -C 2 'capture.ssl_mic:'
```

Check that Discord is linked to **SSL Mic (Input 1)** and that the SSL's
`capture_FL` feeds `capture.ssl_mic`. Check mute and volume with
`wpctl get-volume` using the `ssl_mic` node ID shown by `wpctl status`. If the
links exist and the source is unmuted, record locally before restarting Discord:

```fish
set ssl_sample (mktemp --suffix=.wav); and pw-record --target ssl_mic --channels 1 "$ssl_sample"
```

Speak for a few seconds, press **Ctrl+C**, then listen and remove the sample:

```fish
pw-play "$ssl_sample"; rm -- "$ssl_sample"
```

A clear local recording points to Discord's settings or processing; silence
in both points upstream of Discord.

Arrange an audio interruption when applying PipeWire or WirePlumber changes.
After separately approved activation, use `wpctl status` to confirm the
voice client captures from **SSL Mic (Input 1)**. Check that it picks up
speech but does not send playback to the call. Test playback with and
without voice capture and compare the `ERR` counters in `pw-top`. Check
idle-to-playback separately. Unplug and replug the SSL, and confirm the
mic-only source stays selected and resumes capturing only input 1.

### Session application startup

OpenDeck starts hidden through a user service owned by `graphical-session.target`,
not a delayed Hyprland command. It starts once per graphical session.
Session exit stops its managed process. UWSM's existing Flatpak scope policy
also stops its separate sandbox process tree.

Flatpak bootstrap is timer-driven and does not block desktop startup.
If OpenDeck is missing, successful bootstrap requests its first launch only
while a graphical session is active. The launch request stays active until
logout, so later bootstrap completion does not reopen a closed or failed app.
Bootstrap and each OpenDeck launch enforce the narrow Discord IPC relay grant,
so Discord may start or restart at any time; see the
[OpenDeck reference](reference/opendeck.md).

Inspect failures with `systemctl --user status opendeck opendeck-autostart flatpak-bootstrap`.
Read their logs with `journalctl --user -u opendeck -u opendeck-autostart -u flatpak-bootstrap`.
These commands do not start or restart applications.

### OpenDeck: VTube Studio Native

The `vts-opendeck` flake input pins
[rikkichy/vts-opendeck](https://github.com/rikkichy/vts-opendeck), which owns the
Rust plugin, property inspector, tests, and static Linux packaging. Edit the
plugin in that repository, not this checkout. The package needs neither Wine
nor a host runtime inside OpenDeck's Flatpak.

Build without activating the system. Then copy the archive out of the Nix store
so the Flatpak file picker can access it:

```sh
nix build path:.#vts-opendeck --out-link /tmp/vts-opendeck-result
install -m644 /tmp/vts-opendeck-result/share/com.rikkichy.vtubestudio.streamDeckPlugin \
  "$HOME/Downloads/vts-opendeck-0.1.0.streamDeckPlugin"
```

Install the local archive from OpenDeck's Plugins page. Follow the upstream
[README](https://github.com/rikkichy/vts-opendeck#configure) for API authorization,
model/hotkey setup, credential locations, and troubleshooting. Existing
plugins and profiles remain application-owned. No installation or migration
runs during NixOS activation.

## TCL 27X3B display

The [27X3B](https://www.tcl.com/global/en/monitors/27x3b) has an opt-in
[Hyprland profile](../hosts/nix/dotfiles/ricing/hypr/hyprland/tcl-27x3b.lua).
The existing display rules stay in effect until you add the opt-in below.
Running a NixOS switch alone does not enable the profile.

1. Use DisplayPort on the RTX 3090. Add this line to `~/.config/hypr-user/hypr-user.lua`:

   ```lua
   require("hyprland.tcl-27x3b")
   ```

2. Run `hyprctl reload`; no NixOS switch is needed. In `hyprctl monitors -j`,
   check for 2560×1440 at about 279.96 Hz, scale 1, and a 10-bit `currentFormat`
   such as `XBGR2101010`. Check that the image stays stable when the display wakes.
3. Leave BFI off for 280 Hz (TCL limits it to 140 Hz). Leave OLED protection
   enabled and let pixel refresh complete without cutting power. VRR is disabled
   for every monitor (`misc.vrr = 0` in `hosts/nix/dotfiles/ricing/hypr/hyprland/misc.lua`);
   no monitor rule overrides it. In `hyprctl monitors -j`, confirm `vrr` is off,
   including in a fullscreen game. Hyprland 0.57.2 can skip VRR-only edits on
   reload; if that happens, reconnect the display when convenient to reapply it.
4. The desktop uses SDR; Hyprland's automatic HDR can switch for a compatible
   fullscreen HDR client. Chrome is excluded from automatic HDR to avoid blanking
   on fullscreen transitions. With another HDR client, verify
   the monitor's HDR indicator turns on during HDR content and off afterward.
   Use **META + K** if you want to route audio to the monitor speakers.

To roll back, remove only the `require` line and run `hyprctl reload`. If the
screen is unusable, make the same edit from a text console or SSH as `ri` and
reload the sole Hyprland instance with `hyprctl -i 0 reload`.

## osu!lazer

osu!lazer handles beatmaps, skins, replays and `osu://` links. See the
[osu!lazer configuration reference](reference/osu.md) for what is seeded on
first activation and what the game owns.

## Downloaded Windows games

Keep downloaded games under `~/GamesExternal`, bookmarked in Thunar. In
Heroic, use **Library → Add Game → Show Wine Settings** and choose
**Proton-CachyOS** if installed, or get **GE-Proton** from Wine Manager.
For an installer, use **Run Installer First**, then select the installed
game's `.exe` in the same entry. For an extracted game, select its `.exe`
directly. After adding it once, launch it from Heroic's library.

Only run executables you trust: Wine and Proton are not security sandboxes.

## Fortnite and Easy Anti-Cheat

Fortnite runs through the Epic Games Launcher (`epic-games-launcher`), which downloads
GE-Proton itself and runs it in Steam's FHS runtime. `hosts/nix/pkgs/overlay.nix` pins a
newer upstream `.deb` than Nixpkgs ships; drop that override once Nixpkgs reaches the same
or a newer release. Tournaments are not supported on Linux.

Use Fortnite's DirectX 12 rendering mode. Performance mode (DirectX 11 through DXVK) froze
seconds into a match on this RTX 3090 (driver 620.73.04) with `Xid 109 CTX SWITCH TIMEOUT`,
matching the [NVIDIA raw-access-chains hang](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1409);
DirectX 12 did not.

`hosts/nix/dotfiles/ricing/hypr/hyprland/rules.lua` keeps Fortnite fullscreen. Its window
(class `steam_proton`, initial title `Fortnite  ` with two trailing spaces) opens fullscreen,
its own fullscreen and maximize requests are ignored, and any change that leaves fullscreen,
including a keybind, is set back to fullscreen.

Easy Anti-Cheat Linux v2 only accepts the separate EAC boot, whose CA enrollment and firmware
entry the bootloader install sets up; see [Easy Anti-Cheat boot path](nix-security.md#easy-anti-cheat-boot-path).
Limine's default entry, **NixOS EAC**, reboots into the EAC boot; pick a generation in the
Limine menu for a normal boot or rollback.

EAC's own service binary and units are installed by Epic's setup, not by Nix:
`/usr/local/bin/easyanticheat_eos`, `/usr/lib/systemd/system/easyanticheat_eos.*` and
`/var/lib/easyanticheat_eos`. NixOS's systemd reads `/usr/lib/systemd/system`; the
impermanence module persists all three paths. nix-ld runs the binary unpatched, because
patching it would break its appended code signature. The first Fortnite launch asks for an
administrator password to install it. If that prompt does not appear, install it once in fish:

```fish
curl -fLo /tmp/easyanticheat_eos_setup https://modules-cdn.eac-prod.on.epicgames.com/service/linux_x64/easyanticheat_eos_setup; and chmod +x /tmp/easyanticheat_eos_setup; and sudo /tmp/easyanticheat_eos_setup install standalone --uid=(id -u)
```

The service only runs while a protected game is open and updates itself.
Remove it with `sudo /usr/local/bin/easyanticheat_eos uninstall standalone`.

## Desktop hardware performance

`hosts/nix/boot.nix` selects the cached CachyOS ThinLTO kernel built for `-march=znver4`.
No Zen 5 variant is published; the 9950X3D executes the Zen 4 instruction set. This is not a portable kernel choice.
The provider's pinned package set keeps kernel and module toolchains aligned without rebuilding all system packages for a custom CPU target.
Use the [cache procedure below](#updates-and-prebuilt-systems) before the first build.
The [kernel security section](nix-security.md#local-module-signing-and-integrity-lockdown) owns NVIDIA compatibility and boot acceptance.

`hosts/nix/hardware-policy.nix` sets the cache-rich CCD preference and performance EPP under `amd_pstate=active`.
The explicit `powersave` governor permits dynamic frequency selection and boosting, rather than fixing every core's minimum performance level.
GameMode keeps that governor instead of overriding it.
Its native [L3-topology detection](https://github.com/FeralInteractive/gamemode/blob/1.8.2/daemon/gamemode-cpu.c) selects the larger-cache cores for participating games.
No CPU numbers are hard-coded, and the other CCD remains available for background work.
Use `gamemoderun %command%` in a game's Steam launch options when it does not request GameMode itself.
Ananicy owns process-priority rules. No sched_ext daemon is enabled.

`hosts/nix/modules/system/gaming.nix` loads NTSync for Wine/Proton builds that support the kernel synchronization interface.
Loading the module does not force an unsupported game runtime to use it.
Wooting keeps only its native device-access rules; configure the keyboard with web Wootility in Google Chrome. No global USB polling or audio-buffer override is imposed on the Razer mouse or audio interface.
DDR5-6000 EXPO, firmware settings, voltages, and GPU clocks are not changed by this configuration.

After an approved boot, check `cpupower frequency-info` and the per-policy `energy_performance_preference` values in `/sys/devices/system/cpu/cpufreq/`.
Confirm the X3D cache preference through the bound driver's `amd_x3d_mode` attribute.
For a game started with GameMode, inspect `gamemodelist` and its actual process affinity rather than assuming a core-number layout.
As `ri`, check `test -r /dev/ntsync && test -w /dev/ntsync`.
Compare the same game's frame times and audio xruns before claiming a performance improvement.
Retain a working generation. A successful build on another PC does not prove this hardware's boot or driver behavior.

## Console login

Greetd uses its built-in `agreety` for plain VT1 login after logout, with no
separate greeter package, theme, logo or animation. Boot autologin still opens
UWSM/Hyprland after disk unlock. The Cyrillic console font remains for the
Russian PAM YubiKey cue; the account-password fallback is unchanged.

Greetd does not restart during activation. An approved reboot loads its new
command without terminating the current desktop. See
[native disk unlock and desktop login](nix-security.md#native-disk-unlock-and-desktop-login)
for authentication, recovery and acceptance checks.

## Printing

The desktop configuration does not enable CUPS. A running printing service
may still reflect a different active configuration.

## Desktop service policy

Docker retains its CLI, group access and socket activation, with
`virtualisation.docker.enableOnBoot = false` in the desktop applications module.
The first client starts the daemon. Restart-policy containers do not start merely
because the machine boots. Weekly automatic pruning can also start Docker, and
the daemon does not automatically exit when idle.

Waydroid is enabled in the desktop applications module. Stock Waydroid skips
NVIDIA render nodes, and an AMD-iGPU fallback renders black under Hyprland on
the RTX 3090. `hosts/nix/pkgs/waydroid.nix` therefore builds the pinned
`waydroid-nvidia` v0.2.0 flake input (Shiro836/waydroid-nvidia, hash-checked
release assets, nftables networking). Android 13 renders through ANGLE on
NVK against the host's open NVIDIA kernel module; hwcomposer presents
same-GPU dma-bufs to Hyprland. It only supports the official LineageOS 20
(Android 13) system image; do not switch to newer community images.

Google no longer lists Android 13 in its
[platform security bulletins](https://source.android.com/docs/security/bulletin/2026/2026-03-01).
[LineageOS backports fixes](https://lineageos.org/Infrastructure-Apps-Updates/#security-updates),
but the host build does not verify the installed guest image's patch level.
On the running guest, check `adb shell getprop ro.build.version.security_patch`
against the image's release notes. Do not rely on an unverified image for
sensitive workloads.

`applications.nix` restates upstream's container drop-in (wait for the NVIDIA
render node; `driver-mode verify-active` before start), because NixOS owns the
unit directory. `/var/lib/waydroid-nvidia` is a tmpfiles symlink into
`/var/lib/waydroid`: setup renames vendor images between them, which fails
across separate Preservation mounts.

`sudo waydroid-nvidia-setup` installs and gates the NVIDIA vendor image on the
loaded kernel module. Rerun it after every NVIDIA driver update and reboot;
the container refuses to start until then. `--restore-official-vendor`
returns to the stock vendor image. The first live activation of the udev rule
leaves the render-node device unit waiting; boot coldplug applies it.

The package also pins the Android 13 `libndk_translation` ARM32/ARM64 payload by
revision and SHA-256. Waydroid mounts it directly from the Nix store as an
additional system-overlay lower layer and includes the native-bridge properties
in `/vendor/waydroid.prop`, which Android 13 loads after its image properties.
Keep `mount_overlays = True` in `/var/lib/waydroid/waydroid.cfg`.
Android images, apps and data remain application-owned.

Check with `adb shell dumpsys SurfaceFlinger | grep GLES` (expect
`ANGLE (NVIDIA … RTX 3090 (NVK …))`) and
`adb shell getprop ro.dalvik.vm.native.bridge` (`libndk_translation.so`), then
launch the app and confirm the Hyprland window shows it. APKs with incomplete x86
libraries can still select x86; reinstall those with
`adb install -r --abi arm64-v8a <apk>` without clearing app data.

**Pinch zoom:** hold **left Alt** over the focused Waydroid window. A ring marks
finger 1 at the cursor. Press and hold the left button elsewhere for finger 2,
then drag: finger 2 follows the cursor and finger 1 moves the opposite way
around their midpoint. Release the button to lift both. Android's Show taps
(`adb shell settings put system show_touches 1`, app-owned state) draws the
fingers.

`hosts/nix/pkgs/waydroid-pinch/` is a uinput touchscreen plus a transparent
layer-shell overlay, run by the Home Manager `waydroid-pinch` user service in
`hosts/nix/modules/home/applications.nix`. The Alt bind in `keybinds.lua` sends
`start` over `$XDG_RUNTIME_DIR/waydroid-pinch.sock`. The overlay exists because
Android 13 cancels a touch gesture as soon as the mouse moves over the same
window: it takes the pointer so Waydroid's hwcomposer stops forwarding motion.
Fingers land through input-region holes, since touch focus is fixed at
touch-down. Touch-down moves keyboard focus to Waydroid, so the overlay closes
on button release after a pinch, otherwise on Alt release, Escape or focus
loss. It assumes the fullscreen rule (overlay = Waydroid window) and one
monitor. While the service runs the seat advertises a touchscreen to every
Wayland client, and Hyprland keeps the cursor visible on touch (`input.lua`).
The build generates the xdg-shell protocol as well because layer shell references `xdg_popup`.
Check with `systemctl --user status waydroid-pinch` and `hyprctl devices`
(touch device `waydroid-pinch`).

The desktop session disables Speech Dispatcher, including its user socket,
and desktop networking disables ModemManager. Speech Dispatcher-based screen
readers/text-to-speech and ModemManager-managed cellular/WWAN or modem GPS are
not supported by this policy. Ordinary Ethernet and Wi-Fi remain managed by
NetworkManager.

Blueman stays installed and on the Quickshell service PATH. Home Manager's
`~/.config/autostart/blueman.desktop` sets `Hidden=true`, suppressing only its
login applet/tray through XDG autostart precedence. The Bluetooth control center
opens `blueman-manager` for discovery and pairing. Its native D-Bus activation
can start the applet when needed. Unattended incoming pairing, file-transfer
approval and other applet background features require the applet to be running.
BlueZ and OBEX remain available. Home Manager's Bluetooth-target service owns
the MPRIS bridge, independently of compositor startup.

GVFS and fwupd retain UDisks. Hyprland retains the GTK portal with the explicit
`[ "hyprland" "gtk" ]` default preference. Avahi, Flatpak maintenance,
PipeWire/WirePlumber/RTKit, keyring/GCR/PCSC, firmware updates, gaming helpers and
desktop shell/wallpaper/night-light services retain their configured consumers.
Source publication does not stop live services. Activation and actual
first-client/pairing acceptance require separate operator approval.

## Notes and passwords

Obsidian and Bitwarden are native desktop packages in
`hosts/nix/modules/system/applications.nix`, with their packaged launcher entries.
Obsidian uses the nixpkgs default Electron with native Wayland and GPU acceleration.
Bitwarden uses normal window placement. Hyprland does not force its size or floating state.
Application data and vault settings remain user-owned. No Obsidian vault is created
by the configuration.

Audacity 4 re-enables its welcome dialog whenever the last-shown version sorts
before the running one. `hosts/nix/modules/home/applications.nix` pins a sentinel
above any 4.x; QSettings nests keys with `\`.

### Obsidian wallpaper colours

Matugen renders `~/.config/obsidian/matugen.css` from
`hosts/nix/dotfiles/ricing/matugen/templates/obsidian.css` through `wpp`, `awpp`,
and wallpaper restoration. The snippet changes colours only, preserves Obsidian's
semantic status colours, and targets its default theme.

After activation, run `wpp` to generate the palette. Once you choose a vault,
link the palette into that vault's default configuration folder:

```sh
vault="/path/to/your/vault"
mkdir -p "$vault/.obsidian/snippets"
ln -s "${XDG_CONFIG_HOME:-$HOME/.config}/obsidian/matugen.css" \
  "$vault/.obsidian/snippets/matugen.css"
```

In **Settings → Appearance → CSS snippets**, refresh the list and enable
**matugen**. Repeat for each vault. Use its actual configuration-folder name if
it differs from `.obsidian`. The link command deliberately does not overwrite an
existing snippet.

Obsidian loads the symlink but does not detect changes written to its external
target. Reload Obsidian after wallpaper changes to load the new palette.
The generated target must remain writable, not a Home Manager store symlink.
See [Obsidian's CSS snippet guide](https://help.obsidian.md/snippets) for native
snippet controls.

## Wallpapers and colours

Runtime palettes are generated from a wallpaper: `quickshell/colors.json`, both
`gtk.css`, the btop theme, terminal colours, `hypr/scheme/current.lua` and
`hypr/hyprtoolkit.conf`.
Their templates are tracked, but generated destinations must remain writable.

A fresh installation generates its initial theme from a gradient in
`hosts/nix/dotfiles/ricing/`. The `wallpaper-restore` user unit applies this theme
automatically and restores the selected wallpaper at each subsequent login.
The shell does not remember wallpaper selections. Without this unit, login would show a blank desktop.
The unit reads `~/.local/state/wallpaper/current`, which the wallpaper pipeline writes.
Restoration regenerates every palette from the recorded image, so existing
palette files do not hide template changes or missing outputs.

**Wallpaper collections are user data — restore them from a backup.**
`wpp` opens the shell launcher's wallpaper gallery over `~/Pictures/Wallpapers`;
`awpp` opens its animated-wallpaper gallery. Settings tiles use these same views.
Both galleries show a grid of 16:9 thumbnails. Search by folder or filename;
use the arrow keys to highlight a thumbnail and see its name at the bottom.
Click a thumbnail or press Enter to apply it; Escape cancels. Animated
previews are still frames, not playback.
A missing or empty still collection offers the shipped gradient for selection.
Collection directories are not created by the configuration; `WALLPAPER_DIR`
and `ANIMATED_WALLPAPER_DIR` override them when invoking the helpers.

The awww daemon runs with a read-only home/system, no capabilities or new
privileges, and UNIX-only sockets. Its cache and user runtime directory remain
writable for cached-image restoration and IPC. Collections must remain outside
private `/tmp` and the hidden SSH/GPG/SOPS/keyring paths. Palette generation and
animated playback have separate units and are not covered by this sandbox.

`awpp` reads `~/Videos/Animated Wallpapers` and reports an empty collection.
It starts mpvpaper after extracting a valid frame.
It derives desktop colours from that frame without delaying playback.
A theme-generation failure is reported but does not stop the selected video.
Picking a still with `wpp` displays the image and stops the video before theming.
At login, animated playback does not wait for theme restoration.

Gallery lists return metadata and existing cached thumbnail paths without decoding.
Four workers create bounded 640×360 JPEG previews, prioritizing visible tiles
before one prefetch row. Only visible thumbnails enter Qt's image decode queue;
full-size originals are never decoded by the gallery. Video previews seek to
a keyframe near three seconds, falling back to the start for short clips.
Revision-aware disk caches survive shell restarts and refresh changed files.
VPN, blue-light, power and emoji use native Quickshell views.
The cursor is the static **Bibata Modern Ice** theme:
a white pointer with a black outline and rounded edges, at size 24.
Wallpaper changes do not recolor or replace it. Home Manager owns the cursor
package and GTK/Xcursor settings; Hyprland uses the same theme and size.
See the [cursor contract](reference/cursors.md).

The desktop resets only `/` at boot with a tmpfs root.
Encrypted XFS remains mounted at `/persist`; all of `/home` and explicit system state persist through Preservation.
The writable checkout also persists, so wallpaper records, generated palettes, app sessions, and user collections remain available.
Use the [offline conversion procedure](install.md#offline-desktop-conversion-without-formatting), not a live switch, for the initial cutover.
`preservation.target` requires every preserved mount, and `sysinit.target` requires it.
`/etc/nix` persists as a whole directory, not per-file links, because Attic writes a regular file inside it and rejects symlinks.
Never live-switch (`switch`/`test`) a change that removes a preserved path: stopping that mount
stops `sysinit.target` and with it greetd and the whole session. Use `nh os boot` and reboot instead.
Wallpaper state belongs to `hosts/nix/modules/home/matugen.nix`: `~/.local/state/wallpaper/{current,animated}`
records selections, while `~/.cache/animated-wallpaper` holds rebuildable video
thumbnails and backing frames. Back up the records together with the image
and video collections if restoring the same selections matters. Generated
palettes can be reconstructed from their tracked inputs and the selected
wallpaper. They are not substitutes for collection backups.

Spotify is the native Spicetify package, available from the launcher and music
workspace keybinding. Its [shared color-only theme](shared.md#spotify-and-wallpaper-colors)
follows Matugen. Restart Spotify after generating a new palette.

## Two rules that are easy to break

**Runtime colour outputs must stay writable**, not Home Manager store symlinks.
Do not put those outputs under `xdg.configFile` or configure Home Manager's
GTK CSS options. Its GTK settings and bookmarks remain managed separately.
See [palette ownership](reference/palettes.md#linux-generation-and-write-ownership).
**Edit templates, not generated files**, which are replaced at the next wallpaper.
Shared templates live in `common/dotfiles/matugen/templates/`. Linux-only ones
live in `hosts/nix/dotfiles/ricing/matugen/templates/`.
Thunar uses the base GTK theme's keyboard-focus indicators. Its file view and
sidebar stay visible without animations. Selection text uses the generated
`accent_color`, not an undefined inherited `primary` color.
Use `wpp`/`awpp` after editing: bare Matugen renders palettes, not the complete
wallpaper, terminal and wallpaper-record application.

## Expressive desktop shell

`quickshell.service` runs the pinned Quickshell package with
`hosts/nix/dotfiles/ricing/quickshell/`. The unit's restart trigger includes the QML store path,
so a configuration rebuild updates the unit as well as its files. After separate
activation approval, apply with `nh os switch --no-rom`. No manual notification daemon
or wallpaper daemon should run alongside the managed ones.
The managed shell renders at 120% without changing display scaling or the
scale of apps launched from it.

The left rail contains a folded tray toggle, notifications, the centered
clock/calendar, and occupied workspaces. Empty workspaces are
hidden. Occupied ordinary and special workspaces appear beneath the clock.
Tray icons expand vertically upward without moving the clock or overlapping
the notification button. Escape or the toggle collapses them.
The shell uses bundled, palette-tinted SVG icons, primarily filled Boxicons.
The Sound volume slider uses a filled Material Symbols music note. It sits at
the end of the unfilled track until there is only room on the filled track.
Communication uses `message-circle-dots-2-filled`. Music uses `music-library-filled`,
including missing-artwork placeholders and the sound OSD. Other special workspaces
use `layers-filled`. Icons follow workspace names rather than temporary IDs.
Ordinary workspaces retain their numeric labels.
SVGs, source attribution and licenses live in
`hosts/nix/dotfiles/ricing/quickshell/icons/`. Tint layers are enabled only for
visible, loaded icons. App-provided tray, menu and notification icons remain app-owned.
Microphone, volume, network and Bluetooth remain at the bottom.
The rail uses filled Boxicons for microphone, sound and notifications:
`microphone-filled` / `microphone-slash-filled` follow input mute state.
`speaker-filled` stays fixed regardless of output volume or mute state.
Notification history selects `bell-filled` when nonempty, `bell-check-filled`
when empty, and `bell-slash-filled` whenever DND is enabled, regardless of count.
The notification panel and sound OSD use the same corresponding Boxicons assets.
Network uses `ethernet-filled`, `wifi-filled` or `plug-connect-filled`, with an
`alert-triangle-filled` badge for limited/captive connections. Bluetooth uses
`bluetooth-filled`, with `x-filled` when off or `check-filled` when connected.
Navigation, dropdowns, playback, settings, clear-all and dismiss controls use the
same Boxicons family.
Each of those buttons opens only its own controls: microphone input,
sound output/media, internet connections, or Bluetooth devices. They use native
PipeWire, MPRIS, NetworkManager and Bluetooth models. Bluetooth pairing uses
Blueman, and detailed audio routing uses Pavucontrol.
Internet shows connectivity warnings, Ethernet link speed, and Wi-Fi signal and
security. Wi-Fi networks are always listed while the radio is on. The Internet
panel scans while open and shows a loading indicator until networks appear.
Use the **Ethernet** switch to connect or disconnect a wired link. Wi-Fi connections
have their own **Disconnect** buttons. **Join** shows signal strength, security,
and adapter before prompting for a personal Wi-Fi password. Use **Network
settings** for enterprise credentials or to manage saved networks.
Right-clicking microphone or sound toggles mute. Super+K opens Sound.
Audio popovers place the device dropdown beside the mute switch in the header,
above a full-width slider. On means unmuted. Long device names are truncated.
Sound shows one media player at a time. When several apps have media sessions,
use the player picker to switch between them. The panel prefers a playing session
until you choose a player; your selection stays in place until that session closes.
Wallpaper, night-light, VPN and emoji remain available through the launcher tools.
Blue-light offers schedule, off, 4000K, 3400K and 2700K; VPN offers subscriptions,
exact server selection with latency and public config editing.
Emoji searches pinned Unicode data and copies the selected character to the clipboard.
VPN submenus retain a button to return to the VPN menu.
DND is available in notification history.

The app launcher opens with META on the focused monitor.
It uses a 56px pill-shaped search field, responsive tonal tiles, the current Matugen
palette and Google Sans Flex. Search ranks name prefixes, contiguous matches and
subsequences, with desktop ID, generic name, executable and keywords as fallback.
Down from search enters the grid; arrows select, Enter launches, and Escape closes.
Tab/Backtab moves between controls. Outside clicks and a second META tap dismiss it.
Hover highlights app tiles without showing tooltips.
App names are plain text. App icons use a 48px circular clip with center-cropped
artwork and a live Matugen tint: primary normally, on-secondary-container when
selected. Native colorization preserves shading and transparency.

GTK and Qt use [Mignon-pastel-dark](https://github.com/igorfmoraes/Mignon-icon-theme).
The host packages a pinned upstream revision in `pkgs/ricing/mignon-icon-theme.nix`;
aliases to absent upstream artwork are omitted so normal theme inheritance works.
Missing themed icons fall back to Adwaita/hicolor or application-provided artwork.
App launcher artwork retains the circular clip and Matugen tint rather than Mignon's
original pastel colours.

`Launcher.qml` uses Quickshell's desktop index and change signals, storing only
plain metadata snapshots. The private `expressive-apps` helper uses GIO to filter
desktop visibility and launch by desktop ID: Quickshell 0.3.2 does not expose
`OnlyShowIn`/`NotShowIn`, and its execution API ignores terminal flags and field codes.
GIO returns separate app/tool visibility sets and rechecks the selected mode at
launch. Tool entries require `OnlyShowIn=X-DesktopTools;`; their desktop actions
appear as additional tiles. The session's desktop identity and XDG data paths stay
unchanged. GIO preserves desktop-file launch semantics; `xdg-terminal-exec` selects
Foot through the managed `xdg-terminals.list`. Child stdout and stderr are detached
from the helper's short-lived pipes, while reported launch failures remain visible
in the launcher. Utility command failures also remain visible in the launcher.
No command runner is exposed. Utility desktop IDs remain searchable, but the old
`sunp`, `vpnp`, `powermenu` and `bemoji` executable wrappers are not installed.
Use `quickshell -c expressive ipc call desktop toggle MODE`, where MODE is
`night-light`, `vpn` or `emoji`. Async results are scoped to the opened
view so an earlier request cannot overwrite or close a newer one.

```sh
quickshell -c expressive ipc call desktop toggle launcher
quickshell -c expressive ipc call desktop toggle tools
quickshell -c expressive ipc call desktop toggle microphone
quickshell -c expressive ipc call desktop toggle sound
quickshell -c expressive ipc call desktop toggle network
quickshell -c expressive ipc call desktop toggle bluetooth
quickshell -c expressive ipc call desktop toggle notifications
quickshell -c expressive ipc call desktop toggle calendar
quickshell -c expressive ipc call desktop close
quickshell -c expressive ipc call desktop dismissAll
quickshell -c expressive ipc call desktop dnd
quickshell -c expressive ipc call desktop hide
quickshell -c expressive ipc call desktop reveal
quickshell -c expressive ipc call desktop status
```

IPC selects the same configuration as the service. `reveal` avoids the CLI's
reserved `show` subcommand. Escape and clicking outside dismiss panels.
Calendar, notifications and device controls are compact popovers next to their
trigger, centered vertically on it where screen bounds allow. Hyprland handles
their pop-in and fade, reversed on close. QML keeps a fixed size.
Calendar height follows its contents. Notification history and device controls
scroll within capped heights. Keyboard IPC uses the corresponding rail button
on the focused monitor as its origin. No full-screen overlay is created.
Reduced-motion mode disables this compositor animation as well.
Notification bodies are plain text. DND suppresses popups, not history.
Popups use the Top layer, so a fullscreen window covers them instead of losing
tearing; they still time out into history.
History is memory-only, bounded to 100 entries, and clears on shell restart
or QML reload. Expired notifications remain readable but their actions are
disabled. Transient notifications do not enter history. Critical and explicit
zero-timeout notifications remain until closed. An identical replacement
notification cannot restart its timeout because Quickshell 0.3.1 exposes no
update signal when every field is unchanged.

`awww.service` owns still wallpapers independently of the shell.
`wallpaper-restore.service` waits for its socket and restores the recorded
image. Matugen renders writable `quickshell/colors.json`. Quickshell watches it
and keeps the last valid palette on malformed writes. Missing colors use a
complete dark fallback. Set `QS_REDUCED_MOTION=1` in the user service environment
to disable shell animations.

### Material 3 Expressive design basis

The [official M3 Expressive introduction](https://m3.material.io/blog/building-with-m3-expressive)
informs this desktop's rounded controls, dynamic colours and spatial/effects motion.

The shell combines grouped device popovers, readable typography and flexible
per-monitor controls, with media artwork and playback controls as the focal point.

The article cautions against making essential actions too small, insufficient
contrast, ungrouped information, and too many hero moments. Controls provide
48-pixel hit areas, focus indicators, keyboard operation and accessible names.
Qt dimensions and spring coefficients are desktop adaptations, not claims of
pixel-identical Android tokens. The shell uses relevant components rather than
inserting every FAB/loading shape into a desktop that has no use for it.

The launcher's search geometry and tonal/pressed states use
[M3E's search and button source](https://github.com/matraic/m3e/tree/d9cfac9c91f3957ee4698aa6e984721921ef8b36/packages/web/src)
as a design reference. This is a native QML implementation reusing the shell's
theme and buttons, not a WebView or a dependency on the community web library.

Tray motion adapts Material's [Expressive spring tokens](https://raw.githubusercontent.com/androidx/androidx/androidx-main/compose/material3/material3/src/commonMain/kotlin/androidx/compose/material3/tokens/ExpressiveMotionTokens.kt)
to Qt's native spring integrator. It uses default spatial for expansion/shape,
default effects for opacity, and fast spatial for icon rotation. Geometry
and opacity remain separate so transparency does not bounce. The toggle
uses the bundled `chevron-up-filled` icon. Workspace selection retains its animated
size and rounded-shape transition. Exact geometry and coefficients belong
in the [Quickshell source](../hosts/nix/dotfiles/ricing/quickshell/)
and [engineering reference](reference/quickshell.md).

Implementation reference: [Quickshell v0.3.1](https://git.outfoxxed.me/quickshell/quickshell/src/tag/v0.3.1),
including its native Hyprland IPC and service APIs. The
[socket-lifetime workaround](reference/quickshell.md#palette-and-native-crash-boundary)
is retained as commented code, not applied to the active package.


## RGB lighting

`hosts/nix/lighting.nix` runs `openrgb-off` once at boot, without a GUI, tray app or
SDK server. It sets both ENE RAM modules and the Gainward RTX 3090 to Off, and
sends black in Direct mode to MSI Mystic Light's JAF/JARGB headers.
Detection is limited to the package's registered `ENE SMBus DRAM`,
`Gainward GeForce RTX 3090 Phoenix`, and `MSI Mystic Light X870` detectors.
The complete detector settings are generated in the Nix build sandbox, not at
boot. Every other detector, including Wooting and Elgato, is disabled.
Explicit device-name selectors limit the lighting commands to those controllers.
Other hardware status indicators are outside OpenRGB's supported controls.

The service waits for module loading and udev triggering, then runs as `Type=exec`:
boot targets wait for successful process execution, not RGB detection/completion.
It has a 60-second runtime bound and reports failures in the journal. Controller
I/O still takes time. Lights can remain on briefly while login proceeds.
Firmware/loader time is outside this service's control. No fixed delay is added.

After separately approved activation, reapply with
`sudo systemctl start --wait openrgb-off`. `--wait` waits for the lighting process
to finish. Inspect failures with `journalctl -u openrgb-off`.
The root-only service does not require user-facing OpenRGB udev permissions.

## Updates and prebuilt systems

Update selected pins with `nix flake update nixpkgs home-manager --flake /etc/nixos`.
**nh os switch --update** updates all inputs, rebuilds and switches.
Review and commit `flake.lock` after a successful build.

The desktop uses the Yandex mirror of the official NixOS cache, the official cache itself, and the CachyOS kernel maintainer's signed cache.
Endpoint and public-key declarations live in `hosts/nix/modules/system/nix.nix`.
The mirror serves `cache.nixos.org-1`-signed paths, so it needs no extra trusted key; priority 39 makes Nix query it first, and misses fall through to the official cache (40).
The kernel cache adds trust in a third-party publisher, not an official NixOS build service.
It advertises priority 41, so both official sources are queried first.
The input keeps the provider's own Nixpkgs pin (no `follows`), because only that pin matches its prebuilt kernels.
`stalled-download-timeout` is set because Mihomo's TUN accepts connections locally, so a stalled upstream download fails only through that timeout.
`nix-cachyos-kernel` tracks the provider's [release branch](https://github.com/xddxdd/nix-cachyos-kernel/tree/release), which publishes built kernels.
That branch can trail the stock kernel version until the provider's CI has built a release.
Keep its own Nixpkgs input and pinned overlay. A `follows` override or custom kernel options can lose cache matches.
NVIDIA and v4l2loopback remain separate matching packages and can require local compilation.

Activation is required to install the cache settings in the running daemon, and only root may supply untrusted keys.
For a separately approved first build before activation, this Fish command uses the evaluated source policy without switching the system:

```fish
set settings path:/etc/nixos#nixosConfigurations.nix.config.nix.settings
sudo nix build --no-link --no-update-lock-file --option substituters (nix eval --raw $settings --apply 's: builtins.concatStringsSep " " s.substituters') --option trusted-public-keys (nix eval --raw $settings --apply 's: builtins.concatStringsSep " " s.trusted-public-keys') path:/etc/nixos#nixosConfigurations.nix.config.system.build.toplevel
```

Alternatively, activate the cache settings alone before selecting the kernel.
Cache misses can still compile locally. Signature checks remain enabled; do not bypass them to avoid a build.

The server's signed Attic cache and GitHub publication workflow remain separate
from desktop cache consumption. The desktop does not include `/etc/nix/attic.conf`,
even if that file already exists. Do not run `attic-setup -- client` under this
cache policy. Re-enabling it requires an explicit source-policy change and
the [server cache provisioning and desktop trust procedure](nixos-server.md#public-package-cache-attic).

To avoid ordinary local compilation, inspect the build plan after updating:

```sh
nix build --dry-run --no-update-lock-file \
  'path:/etc/nixos#nixosConfigurations.nix.config.system.build.toplevel'
mkdir -p ~/.local/state
nh os build --no-rom path:/etc/nixos --hostname nix --no-update-lock-file \
  --max-jobs 0 --out-link ~/.local/state/nixcfg-next
```

With no remote builders, `--max-jobs 0` rejects uncached ordinary packages.
Derivations marked `preferLocalBuild`, such as small configuration generators,
can still run locally. A kernel absent from the trusted caches is an ordinary local build.
This command is therefore not a no-compilation guarantee. Binary AppImage
wrapping and Python/script packaging are distinct from native compilation.
The normal build below permits local work with bounded parallelism.

```sh
mkdir -p ~/.local/state
nh os build --no-rom /etc/nixos --hostname nix --no-update-lock-file \
  --max-jobs 2 --cores 8 --out-link ~/.local/state/nixcfg-next
```

The explicit limits cover builds before the two-job/eight-core defaults are
activated. The result link retains the built system against garbage collection.

With separate activation approval, switch that exact snapshot:

```sh
nh os switch --no-rom ~/.local/state/nixcfg-next --ask
```

The link is a snapshot: later edits are excluded, and a failed build can leave
an older result. For next-boot staging, use
`nh os boot --no-rom /etc/nixos --hostname nix --no-update-lock-file`.
Keep known-good generations for
[Limine recovery](nix-security.md#limine-boot-menu-recovery).
**Garbage collection — nh clean all** removes older generations, keeping one per profile.

`nh`'s default `/etc/nixos` and the maintenance rebuild actions read the tree
through Git. Tracked modifications are visible without committing. New source
files need `git add` (or `git add -N` to mark intent without staging their contents).
For approved activation with untracked source files, use
`nh os switch --no-rom path:/etc/nixos --hostname nix --no-update-lock-file`.
Neither mode makes plaintext safe in the tree.
