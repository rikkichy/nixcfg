# Mihomo Networking Reference

Sources: `common/modules/nixos-mihomo{,-killswitch}.nix`, `common/dotfiles/mihomo.yaml`, `common/pkgs/{mihomo-config,vpn.nix}`. Private inputs: [nix-security.md#mihomo-private-inputs](../nix-security.md#mihomo-private-inputs).

## Runtime rendering (`common/pkgs/mihomo-config`)

- Compiled Rust `mihomo-config` runs as root before each Mihomo start (no `RemainAfterExit`, also a Mihomo restart trigger). Takes 7 args: hostname (`x-device-model`), template path, Primary URL path, Quattro URL path, output path, header path, username.
- Reads UTF-8 inputs from `/etc/mihomo/{subscription,quattro}.url` (strips Unicode whitespace and U+001C–U+001F; empty fails) and `/sys/class/dmi/id/product_uuid` (standard 8-4-4-4-12 hex, case-preserved; rejects all-zero/all-f; no HWID file or machine-id fallback).
- Replaces unquoted `${name}` placeholders in `common/dotfiles/mihomo.yaml` with JSON-serialized scalars (`$$` for literal `$`); missing or unknown placeholders abort before publishing either output.
- Generates a random controller bearer token per start, publishes `/run/mihomo-api.header` (`ri`, `0400`, directly under root-owned `/run`) before `/run/mihomo/config.yaml` (`root:root`, `0600`, under `0700` `/run/mihomo`), both via exclusive temp files (`UMask=0077`) + atomic rename. Mihomo reads config via `LoadCredential`.
- Callers must authenticate via `--header @/run/mihomo-api.header` per request (token rotates on restart; never pass in argv). Validate template syntax with `mihomo -t` using synthetic fields only.

## Tunnel and routing invariants

- Keep the TUN device name (`mihomo`) synchronized across:
  1. `tun.device` in `common/dotfiles/mihomo.yaml`
  2. `networking.networkmanager.unmanaged` and `networking.firewall.trustedInterfaces` in `common/modules/nixos-mihomo.nix`
  3. OUTPUT/FORWARD rules in `common/modules/nixos-mihomo-killswitch.nix`
- Controller binds `127.0.0.1:9090` (localhost CORS only, web dashboard disabled); mixed proxy has `allow-lan: false`; Mihomo DNS and TUN DNS hijacking are off (system DNS used); process lookup disabled (`ProtectProc` kept).
- `rule` mode with TLS/QUIC SNI sniffing on port 443, paired scoped proxy + `REJECT` rules, and `MATCH,DIRECT`. Keep `empty-fallback: REJECT` on provider selectors and keep every scoped rule paired with `REJECT` so failed/unsupported flows cannot leak to `MATCH,DIRECT`.
- Keep `x-hwid` and `proxy: DIRECT` on **both** providers: missing/rejected `x-hwid` returns HTTP 200 YAML with a single `0.0.0.0:1` dummy node; without `proxy: DIRECT`, a broken tunnel cannot fetch its own subscription update.
- `profile.store-selected` persists selections in `/var/lib/private/mihomo/cache.db`. Health checks require HTTP 204 (lazy; do not test UDP).

## Kernel egress guard (`common/modules/nixos-mihomo-killswitch.nix`)

- Owns standalone nftables table `inet mihomo_guard` (preserves iptables firewall for Docker/Waydroid). Rejects initrd networking and global `networking.nftables.enable` (which could flush the table).
- OUTPUT and FORWARD hooks default to drop with **no** `established,related` exemption (existing connections cannot leak onto physical interfaces).
- Permits loopback, TUN `mihomo`, private LAN IPv4 + discovery/DHCP, and public IPv4 OUTPUT for the static `mihomo` service UID alone (reused by `DynamicUser = true`). Non-loopback IPv6 is dropped; forwarded containers have no UID exception.
- Loaded atomically via `nft -f`; no `ExecStop` tears it down; NetworkManager and Mihomo require and order after it.

## `vpn` CLI (`common/pkgs/vpn.nix`)

- Installed in `environment.systemPackages` (shared by fish, Quickshell, OpenDeck). Controls `PROXY` (`PRIMARY` / `QUATTRO`), not individual service selectors.
- `vpn nodes` / `vpn list` merges `/proxies/{PRIMARY,QUATTRO}` (live membership) with `/providers/proxies/{primary,quattro}` (`extra[testUrl]` delays, because `PROXY` holds only group names, not provider nodes).
- `vpn use PATTERN` matches case-insensitive regex (one-time manual switch); `vpn select NAME` validates exact live node name (used by pickers).
