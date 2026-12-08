# Services and Performance Reference (`nix`)

Sources: `hosts/nix/{boot,hardware-policy,lighting,storage}.nix`, `hosts/nix/modules/system/{nix,security,session,gaming,flatpak,anticheat}.nix`.

## Polkit under UWSM (`security.nix`, `session.nix`)

- Hyprland and its children run under `systemd --user`, outside greetd's logind session scope, so `allow_active` polkit rules do not apply (login1 falls back to `auth_admin_keep` and session polkit agents cannot answer).
- `security.nix` grants `ri` only the enumerated `org.freedesktop.login1.{power-off,reboot,suspend}*` actions, and `common/modules/nixos-yubikey.nix` grants `org.debian.pcsc-lite.access_{pcsc,card}` (PC/SC uses polkit-enabled `pcsclite`; rejected clients look like a missing daemon — check `journalctl -u pcscd`).
- Diagnose caller scope with `pkcheck --action-id org.freedesktop.login1.power-off --process PID` and `busctl call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager CanPowerOff`.

## Storage durability and watchdogs (`nix.nix`, `storage.nix`, `boot.nix`)

- `/persist` is XFS mounted with `noatime` (metadata journaling only; unflushed store files can zero on power loss). Preserve paired settings in `nix.nix`: `fsync-store-paths = true` and `auto-optimise-store = false` (avoid hardlink pooling in `/nix/store/.links`). `storage.nix` enables XFS metadata scrub timers (not a backup).
- `impermanence.nix` mounts a separate `tmpfs` `/tmp` (`size=50%`) outside the 4 GiB `/` tmpfs so large Nix builds and RTX 3090 VRAM suspend dumps (`hardware.nvidia.powerManagement`) cannot exhaust `/`.
- `boot.nix` enables `cryptroot` `bypassWorkqueues`, `systemd.oomd` (root/system/user slices), 30 s journald sync with `500M` cap, 30 s runtime watchdog, 3 min reboot watchdog, `split_lock_detect=off` (prevents Steam split-lock stalls), byte-capped dirty writeback (`64 MiB`/`256 MiB`), zram watermark tuning, BBR + CAKE + TCP MTU probing/TFO, `fs.suid_dumpable = 0`, `dev.tty.ldisc_autoload = 0`, `vsyscall=none`, `slab_nomerge`, `page_alloc.shuffle=1` (`init_on_free` omitted for gaming cost).
- `hardware-policy.nix` and `session.nix` enable `nvidia-vaapi-driver` (`LIBVA_DRIVER_NAME=nvidia`, `NVD_BACKEND=direct`) and a 10 GiB NVIDIA shader disk cache (`__GL_SHADER_DISK_CACHE_SIZE`).

## 9950X3D scheduling, kernel, and allocator

- Cores 0–7 have 96 MB L3, cores 8–15 have 32 MB. `hardware-policy.nix` sets `amd_x3d_mode=cache` on udev `DRIVER=="amd_x3d_vcache"` (waits for driver bind, unlike racing boot tmpfiles).
- Under `amd_pstate=active`, `powersave` is the dynamic scaling governor (`performance` pins min frequency and disables EPP); udev sets `energy_performance_preference=performance`, and GameMode keeps `powersave` while using native L3 detection.
- `gaming.nix` uses `ananicy-cpp` + CachyOS rules (priority ≠ CPU affinity). No `sched_ext` daemon (previous `scx_lavd` caused runnable-task desktop freezes).
- Default `libc` allocator stays active (hardened-malloc preload broke Spotify CEF startup). Note: `appimageTools` AppImages run under bwrap `--tmpfs /etc` and do not see host `/etc/ld-nix.so.preload`.
- Kernel/NVIDIA stack comes from `cachyos-eac` ([nix-security.md#easy-anti-cheat-boot-path](../nix-security.md#easy-anti-cheat-boot-path)).

## systemd unit rules

- Keep slow oneshots (`flatpak-bootstrap`, `dl.flathub.org`, 10 min timeout) on timers outside `default.target` so `nixos-rebuild switch` does not block at user-unit reload; never hide failures with `|| true`.
- Prefer `systemd.packages` + explicit `wantedBy` (NixOS ignores packaged `[Install]`). Inspect output paths before writing `ExecStart` (e.g. `hyprpolkitagent` is in `libexec/`, not `bin/`).
