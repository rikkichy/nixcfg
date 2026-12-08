# Mihomo Networking Reference

Sources: `common/modules/nixos-mihomo{,-killswitch}.nix`, `common/dotfiles/mihomo.yaml`, `common/pkgs/{mihomo-config,mihomo-template.nix,vpn.nix}`. Private inputs: [nix-security.md#mihomo-private-inputs](../nix-security.md#mihomo-private-inputs).

## Runtime rendering and validation (`common/pkgs/mihomo-config`, `mihomo-template.nix`)

- `common/pkgs/mihomo-template.nix` substitutes `pkgs.mihomo.version` for `@mihomoVersion@` in `common/dotfiles/mihomo.yaml` and validates the rendered template at build time using `mihomo-config --check` (synthetic fields only) and `mihomo -t` with empty stub providers.
- Compiled Rust `mihomo-config` runs as root before each Mihomo start (no `RemainAfterExit`, also a Mihomo restart trigger). Takes 7 args: hostname (`x-device-model`), template path, Primary URL path, Quattro URL path, output path, header path, username. Also supports `--check <template> <output>` (synthetic validation) and `--dry-run <hostname> <template> <primary> <quattro> <output>` (runtime scratch validation without touching live files). Emits safe static error categories only (never prints URLs, tokens, or HWIDs).
- Reads UTF-8 inputs from `/etc/mihomo/{subscription,quattro}.url` (strips Unicode whitespace and U+001C–U+001F; empty fails) and `/sys/class/dmi/id/product_uuid` (standard 8-4-4-4-12 hex, case-preserved; rejects all-zero/all-f; no HWID file or machine-id fallback).
- Replaces unquoted `${name}` placeholders in `common/dotfiles/mihomo.yaml` with JSON-serialized scalars (`$$` for literal `$`); missing or unknown placeholders abort before publishing either output.
- Generates a random controller bearer token per start, publishes `/run/mihomo-api.header` (`ri`, `0400`, directly under root-owned `/run`) before `/run/mihomo/config.yaml` (`root:root`, `0600`, under `0700` `/run/mihomo`), both via exclusive temp files (`UMask=0077`) + atomic rename. Mihomo reads config via `LoadCredential`.
- `mihomo-reload.path` watches `/etc/mihomo/{subscription,quattro}.url`; `mihomo-reload.service` validates inputs with `mihomo-config --dry-run` and `mihomo -t` inside root-only `/run/mihomo-check` before running `systemctl try-restart mihomo.service`.
- NetworkManager's `basic` dispatcher script triggers `mihomo-refresh.service` on physical interface `up` events (ignoring `mihomo`, `lo`, and virtual interfaces), flushing stale connections (`DELETE /connections`), refreshing `primary`/`quattro` providers, and running provider healthchecks via `--header @/run/mihomo-api.header`.
- Callers must authenticate via `--header @/run/mihomo-api.header` per request (token rotates on restart; never pass in argv).

## Tunnel and routing invariants

- Keep the TUN device name (`mihomo`) synchronized across:
  1. `tun.device` in `common/dotfiles/mihomo.yaml`
  2. `networking.networkmanager.unmanaged` and `networking.firewall.trustedInterfaces` in `common/modules/nixos-mihomo.nix`
  3. OUTPUT/FORWARD rules in `common/modules/nixos-mihomo-killswitch.nix`
- Controller binds `127.0.0.1:9090` (localhost CORS only, web dashboard disabled); mixed proxy has `allow-lan: false`; TUN runs `stack: mixed` with `gso: true` (`65536`) and DNS hijacking (`any:53`, `tcp://any:53`) feeding Mihomo's internal `fake-ip` DNS (`198.18.0.1/16`, `ipv6: false`, `nameserver: [system]`, no host `listen` port, `profile.store-fake-ip: true`); process lookup disabled (`ProtectProc` kept).
- `rule` mode with TLS/QUIC SNI sniffing on port 443, paired scoped proxy + `REJECT` rules, and `MATCH,DIRECT`. Keep `empty-fallback: REJECT` on provider selectors and keep every scoped rule paired with `REJECT` so failed/unsupported flows cannot leak to `MATCH,DIRECT`.
- Keep `x-hwid` and `proxy: DIRECT` on **both** providers: missing/rejected `x-hwid` returns HTTP 200 YAML with a single `0.0.0.0:1` dummy node; without `proxy: DIRECT`, a broken tunnel cannot fetch its own subscription update.
- `profile.store-selected` persists selections in `/var/lib/private/mihomo/cache.db`. Health checks require HTTP 204 (lazy; do not test UDP).

## Kernel egress guard (`common/modules/nixos-mihomo-killswitch.nix`)

- Owns standalone nftables table `inet mihomo_guard` (preserves iptables firewall for Docker/Waydroid). Rejects initrd networking and global `networking.nftables.enable` (which could flush the table).
- OUTPUT and FORWARD hooks default to drop with **no** `established,related` exemption (existing connections cannot leak onto physical interfaces).
- Permits loopback, TUN `mihomo`, private LAN IPv4 + discovery/DHCP, and public IPv4 OUTPUT for the static `mihomo` service UID alone (reused by `DynamicUser = true`). Non-loopback IPv6 is dropped; forwarded containers have no UID exception.
- Loaded atomically via `nft -f`; no `ExecStop` tears it down; NetworkManager and Mihomo require and order after it.

## `vpn` CLI (`common/pkgs/vpn.nix`)

- Installed in `environment.systemPackages` (shared by fish, Quickshell, OpenDeck). Controls `PROXY` (`PRIMARY` / `QUATTRO`) by default, or any selector group via leading `-g`/`--group <GROUP>` (`status`, `list`, `nodes`, `use`, `select`).
- `vpn nodes` / `vpn list` merges `/proxies/<GROUP>` (live membership) with `/providers/proxies/{primary,quattro}` (`extra[testUrl]` delays, because `PROXY` holds only group names, not provider nodes).
- `vpn groups` lists all live selector groups and their current nodes; `vpn refresh` refreshes both providers and triggers healthchecks; `vpn doctor` runs read-only diagnostics (service + kill-switch state, API header, `mihomo` TUN IPv4, controller version, active selection, provider counts/alive status, and `0.0.0.0` dummy-node detection).
- `vpn use PATTERN` matches case-insensitive regex (one-time manual switch); `vpn select NAME` validates exact live node name (used by pickers).
