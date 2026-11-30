# AGENTS.md

Public repo `rikkichy/nixcfg`.

## Hard priorities

Earlier wins ties:

1. **Secure.** Keep authentication, encryption, least privilege, recovery boundaries.
2. **Reliable.** No silent failures, no success-shaped fallbacks. Handle interruption, partial state, missing dependencies.
3. **Easy to operate.** One obvious native workflow over extra switches, wrappers, settings.
4. **No repetition.** Reuse existing modules, helpers, authoritative config before adding.
5. **Private.** No analytics, tracking SDKs, third-party telemetry. Operational monitoring never exposes secrets or personal data.
6. **Predictable.** Explicit ownership, scoped changes, unsurprising behavior.

## Hosts

1. `nix` = gaming NixOS desktop — [host rules](hosts/nix/AGENTS.md).
2. `nixos-server` = headless NixOS server — [host rules](hosts/nixos-server/AGENTS.md).
3. `ne` = Apple Silicon M5 Pro MacBook — [host rules](hosts/ne/AGENTS.md).

## Coding rules

- One-line commands, in syntax of shell running them. Interactive shell = Fish; no Bash syntax there.
- Nix-native only. No Bash/Python/similar wrappers.
- Smallest complete solution. No placeholder UI, TODO stubs, speculative abstractions, needless dependencies.
- Reuse existing helpers/patterns first. Share genuinely common policy, not machine-specific details to dedupe lookalike lines.
- Edit authoritative source, not generated files or deployed/store copies. Use existing build/provisioning entry points.
- Refactors keep behavior. No unrequested animations, visual changes, unrelated improvements.
- No code comments. Docs are the center: rationale, constraints, attribution, operator steps → relevant runbook, reference, or scoped instructions. Read the code itself. Only shebangs and `# shellcheck` directives stay.

## Workflow

- Before diagnosing/editing: follow directory guidance below for every affected path, read its engineering reference + operator runbook. Route by symptom and ownership, even for terse requests.
- Read implementation, callers, tests, documented intent before claims. Suggested diagnosis: verify, not endorse.
- Structure: ast-grep. Definitions/references/renames: LSP. Nix option/value claims: `nix eval --raw` (strings) or `--json` (structured).
- Audit finding needs reachable failure path + genuinely missing guarantee. Accepted documented tradeoff ≠ bug without new evidence. Label uncertain findings "needs verification".
- Answer from repo first. Ask only for unresolved requirements or materially different tradeoffs. UI redesign or multi-layer feature: propose design, get agreement before implementing. Never relocate existing controls unasked.
- Shared contract change: first enumerate every affected host and layer (system modules, Home Manager, packages, runtime consumers, tests, docs). Update all consumers together.
- Preserve unrelated/concurrent work. Commit session-owned changes after verification (flake builds read Git). Stage only those, by explicit paths or hunks; never `git add -A` or `git add .`. Editing/committing ≠ permission to push or deploy.

## Security and operational boundaries

- Public repo. Never expose plaintext credentials, private keys, subscription URLs, sensitive identifiers: not in Git, Nix store, arguments, logs, dry-run output, scratch files, docs. Check names/presence, not values. Use existing secret-management path. Private material is not exploration source.
- Keep encrypted storage, authenticated transport where required. Admin/diagnostic surfaces private; service identities least-privileged. Never weaken them to pass a check.
- Never turn authentication error into authorization bypass. No development bypasses in production. Keep documented failure policies, tested recovery paths.
- Validate untrusted input, bound resource use at authoritative boundary. Keep authorization on every mutation path; atomic ownership checks where concurrency matters.
- Never treat unreadable/corrupt state as empty and overwrite it. Keep existing data on failure. Atomic replacement for critical mutable files; rename alone ≠ power-loss durability.
- Source edits ≠ authorization for activation, service restarts, reboot, enrollment, key replacement/retirement, secret changes, destructive operations. Need separate operator approval + owning runbook. Keep recovery access, known-working generations; Nix rollback does not restore out-of-store state.
- Never bypass signing, identity-continuity, secret checks for convenience. Security exceptions: narrow, justified. Deleting exposed text does not rotate leaked credential.
- Keep required third-party licenses/attribution when packaging or redistributing assets. Publish only explicitly permitted artifacts, never whole host closure.

## Verification

- After implementation, run relevant existing checks once: LSP diagnostics, targeted Nix eval/builds, affected test suites. Shared changes: every affected host. Prose-only edits: no host rebuilds.
- Passing eval, build, process start, or green hook ≠ runtime proof. Exercise changed path, observe requested outcome, incl. relevant failure, cancellation, recovery cases.
- UI changes: inspect actual surface, screenshot, narrow-window behavior where relevant. Keep accessibility + reduced-motion behavior. Never ship unseen visuals.
- Regression checks catch consumer-visible behavior, boundaries, failure modes. Not source-text restatement or mock-was-called proof.
- Check what real gate runs. Missing prerequisites, skipped suites, degraded checks, untested platforms ≠ passes. Report exact commands, outcomes, coverage limits.
- Operator-only boot, authentication, activation, live-service checks stay pending until approved and done. Give concrete steps; wait for confirmation before calling them verified.
- Performance claims need actual effective config, comparable current controls, representative independent samples, retained results. Disclose confounders, incomplete coverage. Never call unapplied setting an optimization.

## Documentation

- This file: contributor policy + ownership/runbook index. Nested `AGENTS.md` files: local constraints. Linked runbooks + `docs/reference/`: detailed procedures, engineering contracts. Each fact in canonical location only, not competing tables, transient audit snapshots, private agent memory.
- Docs describe current design + reasons, backed by source pointers or reproducible checks. Link authoritative values, never copy drifting inventories. Never widen security/privacy guarantee beyond demonstrated behavior.
- Update affected canonical docs in same commit as permanent change, after available verification. Separate implemented behavior from pending operator acceptance. No invented docs edits to satisfy a gate.
- Rewriting stale sections: keep valid rationale, documented constraints. History, failed approaches, changelog language → commit history, not runbooks.
- Scoped instructions: short, subtree-specific. No duplicated ancestor rules, no inlined runbooks. Fix stale paths, remove obsolete names, no compatibility prose.

## Directory guidance

`AGENTS.md` files inherit from repo root down to their directory. OMP loads that chain at session startup; changing a tool's working directory does not reload it. Work outside startup scope: read named applicable files before editing. Markdown links are pointers, not automatic imports. OMP task subagents do not inherit `AGENTS.md`: pass relevant constraints + reference paths explicitly when delegating.

| Scope | Instructions |
| --- | --- |
| Shared modules, packages and dotfiles | [common/AGENTS.md](common/AGENTS.md) |
| Linux desktop, hardware and system services | [hosts/nix/AGENTS.md](hosts/nix/AGENTS.md) |
| Headless server, SSH and services | [hosts/nixos-server/AGENTS.md](hosts/nixos-server/AGENTS.md) |
| macOS system, applications and integration | [hosts/ne/AGENTS.md](hosts/ne/AGENTS.md) |
| Installation, provisioning and root package entrypoints | [scripts/AGENTS.md](scripts/AGENTS.md) |
| Runbooks and engineering references | [docs/AGENTS.md](docs/AGENTS.md) |

Shared and desktop instructions point to narrower asset/module/package scopes. `flake.nix` or shared-contract changes also need affected hosts' guidance. Use native directory context, not repo-local skills or custom loader.

## Architecture and ownership

`flake.nix` owns inputs + three host outputs. Hosts explicitly import their system and Home Manager modules. Keep architecture, users, state versions, boot, disks, networking, workloads explicit. Darwin never imports Linux overlays or system modules. No default reuse of desktop hardware, PAM enrollment, secret recipients. `nixcfgPath` = runtime checkout `/etc/nixos`, independent of evaluation and Nix store paths.

| Path | Ownership |
| --- | --- |
| `hosts/<host>/{default,home}.nix` | Identity, users, explicit imports |
| `hosts/<host>/modules/{system,home}/` | System and Home Manager policy |
| `hosts/<host>/{pkgs,dotfiles}/` | Host packages and assets |
| `hosts/nix/{hardware,boot,lighting,storage}.nix` | Desktop hardware, boot, lighting, storage |
| `hosts/nix/dotfiles/ricing/{hypr,quickshell}/` | Live Hyprland config, store-deployed Quickshell |
| `common/{modules,pkgs,dotfiles}/` | Genuinely shared policy, packages, assets |
| `install.nix`, `scripts/install.sh` | Guided Linux installer and dependencies |

`hosts/nix/hardware.nix`: intentionally tracked, machine-specific. Portable shell config → `common/`. Linux modules Linux-only. Linux themes, Foot, systemd user services stay host-owned. Scoped instructions name precise source owners, runtime pitfalls.

External projects own their toolchains. Native VTube Studio OpenDeck plugin: edit in `rikkichy/vts-opendeck`; this checkout only pins and exposes its package.

## Runbooks

- [Linux installation, desktop recovery, checkout adoption](docs/install.md)
- [Desktop apps, shell, themes, maintenance](docs/nix.md)
- [Desktop Mihomo routing and Telegram proxy](docs/nix-networking.md)
- [Disk unlock, Limine recovery, sudo fallback, private VPN inputs](docs/nix-security.md)
- [Darwin bootstrap, apps, recovery](docs/ne.md)
- [Server SSH, remote sudo, Hysteria2](docs/nixos-server.md)
- [Shared shell, editor, rebuilds, Spotify](docs/shared.md)
