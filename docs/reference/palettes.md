# Palettes, Fonts, and Cursors Reference

Sources: `common/dotfiles/matugen/templates/`, `hosts/nix/dotfiles/ricing/matugen/templates/`, `hosts/nix/modules/home/{matugen,foot}.nix`, `hosts/ne/modules/home/matugen.nix`, `hosts/nix/home.nix`.

## Shared templates and writable outputs

- `common/dotfiles/matugen/templates/{terminal-colors.conf,btop.theme,lazyvim.json,spotify-palette.css}` serve both `nix` and `ne`.
- `terminal-colors.conf` uses `key=hex` assignments (colors 0–18, including Fastfetch accents 16–18). Linux parses it into atomic OSC sequences (`~/.local/state/theme/sequences.txt`, pushed to open ptys by `theme-apply` and `cat`ed on Fish start in `hosts/nix/modules/home/foot.nix`), pushes Hyprland border/groupbar/background colors live via `hyprctl --batch`, atomically refreshes opt-in regular-file `<vault>/.obsidian/snippets/matugen.css` snippets registered in `~/.config/obsidian/obsidian.json`, restarts `wallpaper-restore` via `X-Restart-Triggers`, and prunes 30-day wallpaper thumbnails via `systemd.user.tmpfiles.rules`. Darwin translates it to Ghostty syntax in `hosts/ne/modules/home/matugen.nix`, watches macOS `Index.plist` via `launchd`, reloads Ghostty and `btop` via `SIGUSR2`, and seeds Ghostty/Marta themes absent-only. Running Neovim reloads `matugen.json` live on both hosts via `fs_event`.
- **Never deploy generated outputs via `xdg.configFile` or Home Manager GTK CSS options** (read-only store symlinks break theme writes). `~/.config/hypr` stays an out-of-store symlink (`quickshell.nix`) with `hosts/nix/storage.nix` `tmpfiles` `Z` ensuring `ri:users` ownership so `hypr/scheme/current.lua` and `hypr/hyprtoolkit.conf` remain writable.
- Keep GTK3 (`gtk.css`, used by pinned Thunar) and GTK4 (`gtk4.css`, libadwaita CSS variables) as **separate** Matugen entries: pinned Matugen loses earlier paths in multi-output templates.

## Matugen quirks

- `config.source_color_index = 0` prevents interactive prompting in unattended runs.
- `base16` is a **lightness ramp**, not distinct hues (low-chroma wallpapers collapse `base08`–`base0f` to near-black), and `custom_colors` are tone-mapped regardless of `blend`. Keep greys from `base16` and ANSI hues as literals.
- `base16` has its own template namespace (`{{base16.base00...}}`, not `{{colors.base00...}}`).
- `set_lightness` takes an **absolute** lightness, not a delta (`-5` yields black); `set_alpha` requires an alpha-capable format (`hex_alpha`).
- Only nonfatal notifications (e.g. `btop` `SIGUSR2`) belong in Matugen post-hooks; Matugen logs failures and still exits 0.

## Fonts and static cursor

- Font family names differ from package/advertised names (mismatches silently fall back):
  - `hosts/nix/pkgs/ricing/google-sans-rounded.nix` → family **`Google Sans Flex`**, style **`Rounded`** / **`Bold Rounded`** (`Google Sans Flex Rounded` resolves to regular).
  - `nerd-fonts.departure-mono` → family **`DepartureMono Nerd Font`** (verify monospace with `fc-match -f '%{family[0]} %{spacing}\n'`, expect `100`; package may ship `.otf` rather than `.ttf`).
- Desktop cursor (`hosts/nix/home.nix`): static unmodified `bibata-cursors` (`Bibata-Modern-Ice`, size 24), kept aligned with `hosts/nix/dotfiles/ricing/hypr/variables.lua`. Hardware-plane cursors may omit from screenshots; `hyprctl setcursor` returning `ok` does not prove theme load.
