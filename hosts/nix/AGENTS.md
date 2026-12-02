# Desktop host `nix`

Machine-specific x86_64 Linux desktop, not portable host profile.
Ryzen 9 9950X3D, RTX 3090, 32 GB DDR5-6000, MSI X870 Gaming Plus WiFi; user `ri`.
Paths below repository-relative. Operator procedures: [the desktop guide](../../docs/nix.md).

## Ownership and routing

- `default.nix` + `home.nix` explicitly import system and Home Manager policy.
- `hardware.nix`, `boot.nix`, `hardware-policy.nix`, `storage.nix`, `lighting.nix`
  own this machine's disks, boot, CPU, storage, RGB. No regenerating or generalizing its hardware as cleanup.
- `modules/system/` owns Linux services, networking, security, gaming, applications.
- [Home Manager guidance](modules/home/AGENTS.md) owns application integration, shell deployment, wallpaper services.
- [Desktop asset guidance](dotfiles/ricing/AGENTS.md) owns Hyprland, Quickshell, Linux theme sources.
- [Package guidance](pkgs/AGENTS.md) owns desktop overlay, packages, sandbox boundaries.
- Shared modules/packages/assets also require [common guidance](../../common/AGENTS.md); do not copy their policy into host modules.

## Boot and authentication

Read [boot/authentication engineering](../../docs/reference/boot-auth-secrets.md) +
[security/recovery procedures](../../docs/nix-security.md) before touching these paths.

- Keep exactly one `cryptroot` mapping. It backs `/persist`; impermanence module owns tmpfs `/`.
  Add FIDO2 options to that mapping, not another mapping of same partition.
- Preserve USB/HID support, working passphrase slots, password fallback. Never add `headless`
  or depend on private keys inside locked root to unlock it.
- `sudo` and `sudo-i` both need sufficient U2F plus password and account/session checks.
  Do not use global U2F, NOPASSWD, `nouserok`, or `alwaysok` as substitutes.
  Preserve numeric PAM `=0` arguments; Nix omits boolean false.
- Desktop PAM origin/appid = `pam://nix`. Preserve existing mapping entries; use persistent
  backing file, not its volatile consumer symlink, for separately approved provisioning.
- greetd's explicit sufficient U2F rule precedes delegated `login` checks. Boot autologin follows
  either LUKS unlock method, not proof of particular factor. Never restart greetd to test login.
- Enrollment, reboot, physical acceptance need separate approval. Keep authenticated recovery
  shell, working generation, passphrase, recovery ISO. Rollback does not restore enrollment or keys.
  Never reset tokens or remove fallback slots to work around failure.
- EAC specialisation (`modules/system/anticheat.nix`, `pkgs/cachyos-eac.nix`) boots CachyOS-signed
  kernel and systemd-boot: never sbctl-sign, patch or rebuild them; keep EAC NVIDIA modules at the
  userspace driver version. Read [EAC boot path](../../docs/nix-security.md#easy-anti-cheat-boot-path).

## System and network constraints

Read [services/performance](../../docs/reference/services-performance.md) before changing system policy.

- Keep login1 + PC/SC polkit rules narrowly scoped to existing action IDs and user.
  UWSM processes may be outside logind session; diagnose actual caller, not broaden grants.
- Preserve paired store durability settings (`fsync-store-paths`, no store hardlink optimization).
  XFS metadata scrub is not backup; retain recovery closures before repair.
- Use cached CachyOS `zen4` LTO kernel's own module package set; keep its pinned overlay, without `follows`.
  Do not re-enable sched_ext as generic optimization.
  CPU priority ≠ affinity; preserve cache-CCD + dynamic EPP policy unless measured evidence warrants change.
- Keep default allocator unless real application startup checks prove replacement safe.
  AppImage sandboxes do not necessarily see host preload; inspect actual namespace.
- Prefer package-shipped units with explicit targets. Keep slow installation/update oneshots out of
  login critical path; bound startup, report failures, never hide them with `|| true`.
- For shared Mihomo changes, read [networking engineering](../../docs/reference/mihomo.md)
  and [the desktop VPN runbook](../../docs/nix-networking.md).
  Keep secret inputs runtime-only, authenticated loopback control, aligned TUN names, scoped firewall rules,
  upstream sandbox. Controller status alone is not tunnel/connectivity proof.
