# AGENTS.md

Public repo `rikkichy/nixcfg`.

## Priorities (earlier wins ties)

1. **Secure** — preserve auth, encryption, least privilege, recovery boundaries.
2. **Reliable** — fail loudly, no silent/success-shaped fallbacks; handle interruption and partial state.
3. **Simple** — one native workflow over extra switches, wrappers, or settings.
4. **DRY** — reuse existing modules, helpers, authoritative config.
5. **Private** — no analytics, tracking SDKs, or telemetry; never expose secrets or personal data.
6. **Predictable** — explicit ownership, scoped changes.

## Hosts

1. `nix` — x86_64 NixOS gaming desktop (`ri`) — [hosts/nix/AGENTS.md](hosts/nix/AGENTS.md)
2. `nixos-server` — x86_64 headless NixOS server (`ri`) — [hosts/nixos-server/AGENTS.md](hosts/nixos-server/AGENTS.md)
3. `ne` — Apple Silicon macOS (`rii`) — [hosts/ne/AGENTS.md](hosts/ne/AGENTS.md)

## Coding rules

- One-line commands in the running shell's syntax (interactive shell = Fish).
- Nix-native only; no unnecessary Bash/Python wrappers.
- Smallest complete fix; no placeholder UI, TODO stubs, speculative abstractions, or unrequested visual/behavior changes.
- Edit authoritative source, never generated files or store copies.
- **No code comments** (only shebangs and `# shellcheck` directives). Put rationale, constraints, and attribution in docs or scoped `AGENTS.md`.

## Workflow

- Read applicable directory `AGENTS.md` + referenced docs before diagnosing/editing. Treat suggested diagnoses as hypotheses until verified in code.
- Use `ast-grep` for structural searches.
- Shared contract change: enumerate every affected host/layer and update all consumers together.
- Commit completed task changes locally (after checking for secrets) once a task finishes so edits can be cleanly reverted; push or deploy only on explicit request. On explicit commit requests, include all staged, unstaged, and non-ignored untracked changes unless narrowed.

## Security and operational boundaries

- Public repo: never expose plaintext credentials, private keys, subscription URLs, or sensitive identifiers in Git, Nix store, argv, logs, scratch files, or docs.
- Never weaken auth, encryption, firewall, or least-privilege boundaries; never overwrite unreadable/corrupt state as empty; use atomic replacement for critical mutable files.
- Source edits never authorize activation, service restarts, reboot, enrollment, key changes, or destructive operations.
- Keep required third-party licenses/attribution when packaging or redistributing assets.

## Verification

- **Do not run verification unless the user explicitly requests it** (tests, linters, diagnostics, evals, builds, smoke checks, UI previews). A request to edit or commit is not permission to verify. This overrides verification instructions in scoped files and docs.
- When tests are requested, run them inline in the Python eval tool; never write test files.
- When verification runs, report what ran, what passed, and what remains unverified.

## Documentation

- Audience is agents, not end users. Current state only — never add changelogs, history, or tombstones for removed features.
- One canonical owner per fact; link source instead of copying inventories or UI geometry. Update affected docs in the same change.
- Scoped `AGENTS.md` files hold short subtree-specific invariants and pointers; do not repeat ancestor rules.

## Directory index

`AGENTS.md` files inherit along the working directory (changing a tool's cwd does not reload them). Read named files before working outside startup scope; pass relevant constraints explicitly to subagents.

| Scope | Instructions |
| --- | --- |
| Shared modules, packages, dotfiles | [common/AGENTS.md](common/AGENTS.md) |
| Desktop Linux (`nix`) | [hosts/nix/AGENTS.md](hosts/nix/AGENTS.md) |
| Headless server (`nixos-server`) | [hosts/nixos-server/AGENTS.md](hosts/nixos-server/AGENTS.md) |
| macOS (`ne`) | [hosts/ne/AGENTS.md](hosts/ne/AGENTS.md) |
| Installers and setup helpers | [scripts/AGENTS.md](scripts/AGENTS.md) |
| Documentation rules | [docs/AGENTS.md](docs/AGENTS.md) |

## Architecture

`flake.nix` owns inputs and host outputs; hosts import modules explicitly. Darwin never imports Linux overlays or systemd modules. `nixcfgPath` = `/etc/nixos`.

- `hosts/<host>/{default,home}.nix` — identity, users, explicit imports
- `hosts/<host>/modules/{system,home}/` — system and Home Manager policy
- `hosts/<host>/{pkgs,dotfiles}/` — host packages and assets
- `hosts/nix/{hardware,boot,hardware-policy,lighting,storage}.nix` — machine-specific desktop hardware/boot/storage/RGB
- `common/{modules,pkgs,dotfiles}/` — shared policy, packages, assets
- `install.nix`, `secureboot-setup.nix`, `scripts/` — guided Linux installer and desktop Secure Boot helper
- External plugin repo `rikkichy/vts-opendeck` owns its own source/toolchain; this checkout only pins and exposes its package.

## Docs

- [docs/install.md](docs/install.md) — Linux installer, offline recovery, checkout adoption
- [docs/nix.md](docs/nix.md) — Desktop apps, hardware, audio, rebuilds, subsystem index
- [docs/nix-networking.md](docs/nix-networking.md) — Desktop Mihomo VPN and Telegram proxy
- [docs/nix-security.md](docs/nix-security.md) — LUKS/FIDO2, systemd-boot, Secure Boot, EAC, sudo U2F, Mihomo inputs
- [docs/ne.md](docs/ne.md) — Darwin bootstrap, Brew, apps, profiles, recovery
- [docs/nixos-server.md](docs/nixos-server.md) — Server SSH, remote sudo, Mihomo, OpenBot/Obsidian
- [docs/shared.md](docs/shared.md) — Rebuild commands, shell, Neovim, Antigravity, Discord, Spotify
