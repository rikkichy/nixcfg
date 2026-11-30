# Shared shell, editor, and applications

Related: [Desktop Linux](nix.md) · [macOS](ne.md) · [Server](nixos-server.md)

## Rebuild commands

All three hosts import the system module `common/modules/nh.nix`, which installs
`nh`, sets `NH_FLAKE=/etc/nixos`, enables flakes and sets default substituters. Use `nh os switch --no-nom` on desktop
`nix`, `nh os switch` on the server, and `nh darwin switch --hostname ne` on the Mac.
Keep `--hostname ne` when the Mac's
local hostname differs from the flake attribute. The server does not need
Home Manager for this shared command. Run as your normal user. `nh` requests
elevation as needed. An explicit `NH_OS_FLAKE` takes precedence over `NH_FLAKE`
for OS commands. For an explicit checkout/host, use
`nh os switch path:/etc/nixos --hostname nixos-server` or
`nh darwin switch path:/etc/nixos --hostname ne`.
Switching activates the configuration and requires separate operator approval.
Source edits and successful verification do not grant that approval.
All three hosts use `nh` from the main Nixpkgs input, with its built-in progress renderer.
`--no-rom` selects native Nix output. The examples use its alias `--no-nom`.

`--no-update-lock-file` rejects implicit pin changes. See the
[desktop prebuild workflow](nix.md#updates-and-prebuilt-systems) to retain a
built system for later activation.

All three hosts use the default `cache.nixos.org` substituter with official
NixOS signature verification and the existing trusted key.

## Shared shell and editor

All three hosts import `common/modules/shell.nix` through Home Manager for their
primary user. It owns portable CLI packages, Fish abbreviations and
aliases, Starship, zoxide, direnv, Matugen, Departure Mono Nerd Font, and shared
Starship/fastfetch/btop/micro configuration. Home Manager's native modules own
fzf, Starship and zoxide packages and Fish integration. zoxide retains `--cmd cd`.
fzf supplies Ctrl-R for command history, Ctrl-T for file selection, and Alt-C for directory selection.
Selecting a history entry inserts it without executing it.
Fish 4 owns OSC 133 prompt markers without a custom prompt-start hook.
Optional local Fish additions belong in `~/.config/fish/user-config.fish`,
sourced after fzf, Starship, zoxide and host terminal initialization.
A missing file is ignored. Errors from an existing file remain visible.
Host modules own platform-specific shell initialization and terminal integration.
The managed btop configuration contains theme overrides only. Other settings
follow the packaged btop defaults.

Run `larp soviet` for the red-and-ivory `soyuz-workstation` prompt and Fish colors.
Use `larp deep-space` for the quiet, two-line Discovery prompt with red accents and the actual username and hostname.
Run `larp` without arguments to restore the appearance from before the first switch.
The choice is session-local and does not write universal Fish settings.
The real hostname and terminal palette remain unchanged.
Both themes inherit the shared Starship configuration and preserve project context and the stale-devShell warning.

All three hosts use a shared `omp` launcher backed by Nix-managed Bun.
On first launch, Bun installs [`@oh-my-pi/pi-coding-agent`](https://github.com/can1357/oh-my-pi#install) into its user cache.
Each launch checks npm's `latest` tag and updates before starting OMP.
[Bun handles cached execution](https://bun.sh/docs/pm/bunx) when the registry is unavailable.
The first launch requires network access. OMP releases are not pinned by `flake.lock`
or restored by a Nix rollback. No update timer or activation-time download is needed.
The shared Fish initialization puts this launcher ahead of Brew or Bun-global installations.
After activation, open a new terminal. OMP settings, credentials, and sessions live in `~/.omp`.
Homebrew cleanup is disabled; uninstall a duplicate `can1357/tap/omp` formula only with separate approval.

The shared OMP extension [`larp.js`](../common/dotfiles/omp/larp.js) adds `/larp`,
which opens a picker that sets the status-bar model label to `Mythos 5.5`,
`Selkie 1.6`, or `Ivrie 1.6` for the current session's model.
Pick `Actual model` to restore the real label. OMP has no label hook,
so the extension swaps the model's display name, not its id: requests still
target the real model, but other places that show that model's name, such as
the model picker and Cursor's display-name metadata, also show the label while
it is on. This display-name getter is a deliberate shortcut; replace it with a
label hook when OMP gains one. Each change sets an empty `larp` status, which
invalidates OMP's cached status bar without adding visible text.
Home Manager installs it on all three hosts; activation requires
separate approval, then start a new OMP session.
To try the source without activation, launch
`omp -e /etc/nixos/common/dotfiles/omp/larp.js`.

The [OMP network guard](../common/dotfiles/omp/public-ip.js) blocks literal
`curl` lookups to listed public IP services and blocks `vpn ip`. It also
blocks VPN changes such as `vpn use`, `vpn select`, and `vpn subscription`
with a selection argument. Read-only VPN commands remain available.
The denial directs the agent to ask the operator to make any needed change.
This check applies to literal OMP Bash commands. It does not inspect other
tools, separate scripts, controller requests, or dynamically constructed commands.

The [`system_load` tool](../common/dotfiles/omp/system-load.js) shows current
CPU, memory, and GPU load and the largest processes. The Home Manager-managed
`~/.omp/agent/AGENTS.md` requires the agent to call it before heavy work in every
project. The tool description tells the agent how to leave headroom. The tool provides
information only. It does not limit a task that grows after the check.
On macOS, the CPU breakdown uses the core-tier names and physical core counts
reported by the OS. If the breakdown is unavailable, the tool shows only the total.
GPU load uses `ioreg` on macOS and `nvidia-smi` on Linux.

`common/modules/language-servers.nix` owns the server commands, arguments and
settings shared by Neovim and OMP. Both clients reference the same Nix-store
executables without adding language runtimes to the global PATH.
The shared shell module generates `~/.omp/agent/lsp.json` for OMP's default
profile. Project LSP overrides and other OMP profiles remain independent.
OMP detects servers from project-root markers, so launch it from the project root.
The generated OMP profile disables alternative servers such as nil, pyright and
pylsp so each language keeps one explicit server even when others are on PATH.
Neovim attaches a server without file types to every buffer, and the shared
table's `fileTypes` are OMP extensions, so `common/modules/neovim.nix` maps
Neovim file types separately.

nixd uses the current host's package set, all three system option sets, and
the current host's Home Manager options. Its evaluation expressions use
`/private/etc/nixos` on Darwin because Nix's path fetcher rejects the `/etc` symlink.
The runtime checkout remains `/etc/nixos`. Both clients use nixfmt for Nix formatting.

The OMP launcher supplies a config overlay enabling native AST search and
diagnostics after edits and writes without replacing mutable user settings.
Additional `--config` overlays can override these launcher settings.
The `omp config get` subcommand reports persisted settings, not this agent-launch overlay.
Native AST tools are independent of the standalone Nix-managed `ast-grep` CLI.
Nix's grammar downloads on first use, so a fresh offline installation needs a populated grammar cache.
AST rewrites are syntax-based, not symbol-aware. Use LSP for references and renames.
Diagnostics and AST matches do not prove builds, activation, boot, or runtime behavior.
See [AGENTS.md](../AGENTS.md) for repository development policy.

Repository instructions use nested `AGENTS.md` files beside the source.
OMP automatically loads the root-to-working-directory chain when a session starts.
It does not reload that chain when a tool changes directories; when starting at
the root or crossing into another subtree, follow the directory index in
[AGENTS.md](../AGENTS.md) before editing. Scoped files contain the immediate rules;
[engineering references](reference/) retain detailed contracts without loading
unrelated domains into every session. Markdown links do not inline their targets.
Task subagents do not inherit `AGENTS.md`, so delegation must carry the applicable
constraints and reference paths explicitly. Existing global/plugin skills remain independent.

Future Home Manager deployments require separate activation approval.

The server's `hosts/nixos-server/home.nix` imports only the shared shell module.
Fish is `ri`'s system login shell. Reconnect SSH after activation to start it.
Conflicting managed files are preserved with `.before-home-manager`. Existing
backups are not overwritten.

Only the desktop and Mac import `common/modules/neovim.nix`, which installs
Neovim as the default terminal editor with [LazyVim](#lazyvim) as its default profile.
Edit the shared modules rather than generated store files. Restart Neovim after
activation to use the new configuration. The Linux editor shortcut and VPN config
action open Neovim in Foot. macOS has no managed GUI editor or file associations;
existing associations remain user-owned. Zed's package, generated settings,
captured theme and activation integration are removed; existing user data and
installed unmanaged copies are not deleted.

Project environments still come from direnv.
If nix-direnv loads a previous environment after evaluation fails, Starship displays `stale devShell`.
This warning means that the current project environment did not evaluate successfully.
Fix the project shell, then run `nix-direnv-reload` to reload it.
The warning clears when direnv supplies a successfully evaluated environment.
Fallback remains enabled for offline use.

Neovim's Node provider is tool-scoped, not a global project toolchain. The shared
servers cover only languages present in this repository; other projects supply
their own servers through their development shells.
Darwin uses Nix-managed rustup with mutable, project-owned toolchains.
Install `rust-src` and `rustfmt` for each project toolchain that needs standard-library navigation and formatting.
Linux supplies default Rust tools and sources. Project development shells can override them.
QML language-server support belongs to desktop `nix`, with Qt and Quickshell
imports shared by both clients. Darwin retains QML syntax support.
The headless server receives the portable servers, without Qt or Quickshell.

### LazyVim

After an approved switch on the desktop or Mac, run `nvim` for LazyVim.
Run `NVIM_APPNAME=nvim nvim` for the plugin-free profile with built-in completion,
LSP integration and format-on-save. The two [profiles](https://neovim.io/doc/user/starting.html#%24NVIM_APPNAME)
keep separate configuration and state.

[LazyVim](https://www.lazyvim.org/) uses the same Nix-managed language servers.
[The profile module](../common/modules/lazyvim.nix) pins plugins and parsers through Nixpkgs.
First launch does not download plugins. Add extras in Nix instead of `:LazyExtras`.
Mason and project-local `.lazy.lua` specs are disabled. lazy.nvim identifies a
plugin by its directory basename, so the plugin root links each plugin under its `pname`.

LazyVim uses the wallpaper palette from Matugen. Generate it with `wallpaper-theme`
on macOS or select a wallpaper with `wpp`/`awpp` on Linux. Open a new LazyVim
session or run `:colorscheme matugen` to reload it. Before the first generation,
LazyVim uses Neovim's built-in colors.

Press `Space g g` in LazyVim to open Lazygit at the Git root. The shared shell
already provides `lazygit` and the Fish abbreviation `lg`.

### OMP startup host context

The shared shell module generates `~/.omp/agent/rules/nixcfg-host.md` from the
host and Home Manager configuration. OMP loads its full body as an always-apply
rule before the first user message, including in task subagents.

The module also installs
[`nixcfg-execution.js`](../common/dotfiles/omp/nixcfg-execution.js) under
`~/.omp/agent/extensions/`. Its native `before_agent_start` handler adds
launch-time execution context before the first model request, including in
subagents. It includes the local OS-reported CPU model, logical core count and
total RAM, not current load or resource limits. It uses inherited SSH
environment and conventional container indicators, preserves combined
SSH/container signals and does not expose peer addresses or environment values.
Absence of indicators does not prove a bare-metal local session. Detection relies
only on these markers, so an unmarked container reports as local; add native
runtime probes if unmarked containers matter. No wrapper or model tool call is
needed. `--no-extensions` skips this dynamic field unless explicitly loaded.
Existing user context and rules remain independent. Conflicting unmanaged files
use the host's normal Home Manager backup policy rather than being force-overwritten.

The static rule combines the installed host and Nix platform, and identifies the
primary user, configuration model and configured desktop. These are not a live
hostname/account lookup, an SSH target or proof of an active GUI session.
Activation requires separate approval. Start a new OMP session afterward. Named
profiles and `PI_CODING_AGENT_DIR` use their own rule directories and do not read
the default directory. Do not copy machine identity rules between hosts.

[`antigravity-context.js`](../common/dotfiles/omp/antigravity-context.js) applies
only to the `antigravity-cli` provider. Google's backend rejects requests whose
`agy` system prompt carries omp's instructions with a generic
`RESOURCE_EXHAUSTED` 429, which `agy` retries silently, so omp appears to load
forever. The extension clears that system prompt, pins the initial instructions
to the first user message in session state, and prepends updated instructions
only to the new user turn when the system prompt changes so `antigravity-cli`
can restore its checkpoint across `/restart` instead of replaying the full chat.
Its tests restart with a changed system prompt and require the earlier messages
to stay byte-identical, with no duplicate state entries during the tool loop.
Other providers are unchanged.

## Discord

The desktop and Mac install vanilla Discord from Nixpkgs, without client mods,
declarative plugins or wallpaper theming. Discord owns its account data and
preferences; activation does not clear its profile.

On macOS, activation stages the package's `share/discord/modules` for Finder launches.
The signed executable stays unchanged, and the existing updater restrictions remain enabled.
See the [Discord reference](reference/discord.md) for package ownership and verification.

## Spotify and wallpaper colors

The desktop and Mac import `common/modules/spotify.nix`. The pinned
`spicetify-nix` input patches Spotify at build time. Do not install a second
unmodified Spotify package. The Wallpaper theme replaces color variables only:
no custom theme CSS or JavaScript, extensions, custom apps, assets, fonts or layout
changes. Native RTL rules are retained. The theme's native Spicetify patches
load the rewritten JavaScript modules and bootstrap metadata with every add-on
disabled, using the unmodified Nixpkgs CLI. Package checks require exactly one
module loader before the snapshot and one matching bootstrap configuration.
Their class names must match Spicetify's rewritten stylesheets.

Both hosts render `common/dotfiles/matugen/templates/spotify-palette.css` into
writable `~/.config/spicetify/colors.css`. Spotify's normal XPUI stylesheet points
to that file: the Linux package contains the link. Darwin links the deployed
resource after Home Manager copies the app. An absent palette is seeded with
Spotify's default colors, without overwriting existing wallpaper colors.

Run `wpp`/`awpp` on Linux or `wallpaper-theme` on macOS, then fully restart Spotify
to load the palette. There is no stylesheet watcher, local web server, or remote
debugging endpoint. Spotify/Spicetify updates follow the Nix input pins. Client
compatibility still requires keeping those pins current. See the
[Mac guide](ne.md#spotify-and-spicetify) for update-cache protection and recovery.
