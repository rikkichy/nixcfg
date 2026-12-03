# Launchers and desktop tools

[Quickshell guidance](../../hosts/nix/dotfiles/ricing/quickshell/AGENTS.md) · [Host desktop-tools guide](../nix.md#rebuilds-and-desktop-tools)

Source ownership paths below are repository-relative.

## Ownership and launcher visibility

- `hosts/nix/modules/home/desktop-tools.nix`: general, wallpaper and Nix maintenance desktop entries; picker entries for VPN, blue-light and emoji call Quickshell IPC directly.
- `hosts/nix/modules/home/matugen.nix`: wallpaper pickers and theming dependencies. See [wallpapers](wallpapers.md).
- `hosts/nix/dotfiles/ricing/hypr/hyprland/keybinds.lua`: launcher release bindings.
- `hosts/nix/dotfiles/ricing/quickshell/Launcher.qml` and `desktop-apps.py`: shared app/tool grid, native index integration and GIO visibility/launch bridge. `hosts/nix/modules/home/quickshell.nix` packages the helper and configures Foot as the XDG terminal.
- `hosts/nix/pkgs/ricing/mignon-icon-theme.nix`: pinned Mignon icon package. `applications.nix` selects `Mignon-pastel-dark` for GTK and Qt. Broken upstream aliases are omitted, preserving inherited icon fallback.

`UtilityPicker.qml` supplies the launcher's native VPN, blue-light and emoji views. `UtilityData.js` parses exact VPN rows and pinned Unicode data. `quickshell.nix` supplies command dependencies and `QS_EMOJI_DATA`/`QS_VPN_CONFIG`.

Bare Meta opens the apps-only grid on the focused monitor, and Meta+Alt opens Settings. Both use the [native shortcut path](quickshell.md#ownership-and-api-boundaries). The same chord dismisses its mode; the other chord changes modes. Quickshell supplies desktop metadata and change signals. GIO supplies separate app/tool visibility sets and performs launches because Quickshell 0.3.2 does not expose desktop visibility restrictions or fully implement desktop-file execution. Metadata snapshots must not retain native objects. The helper receives mode, exact desktop ID and optional action ID as separate argv items; it rechecks visibility and action membership at launch. GIO preserves terminal, working-directory and field-code semantics. `xdg-terminal-exec` uses the managed `foot.desktop` preference.

The GIO visibility snapshot loads at shell start and refreshes on native desktop-entry
changes, so the first open needs no scan. Opening an unchanged Apps or Settings view does not spawn another scan.

Tool entries declare `OnlyShowIn=X-DesktopTools;`. The helper checks that marker and native desktop visibility without changing the session's desktop identity or XDG directories. Native tool actions appear as additional tiles. Search starts empty with normal matching, not an injected keyword. Release bindings handle either modifier-release order and left/right keys. Another Meta+Alt shortcut shadows those bindings.

Settings shows bundled, palette-tinted Boxicons for built-in tools, keyed by desktop ID. Other tools and desktop actions retain their supplied artwork without cropping or tinting. Desktop entries still use their declared icon names and native theme inheritance outside Settings. Public pickers each have a desktop entry. Search includes filename, name, generic name, Exec and keywords. PATH-wide executable listing stays disabled.

Wallpaper tiles open the same launcher's gallery through `wpp`/`awpp` and
`desktop wallpaper MODE DIRECTORY` IPC. The gallery has large 16:9 previews
and filename search. Metadata-only lists include cached thumbnail paths.
Four bounded workers generate small JPEG previews for either
gallery, serving visible rows before prefetch. Qt decodes only visible thumbnails:
prefetch warms files, not `Image` items, because Qt's LIFO image loader must see
only visible tiles. The model retains only small URL metadata; decoded images use
Qt's bounded pixmap cache.
Source revisions invalidate caches. Helpers revalidate selections before applying.
Selecting a wallpaper closes the gallery immediately while the helper applies it in
the background. Applies run one at a time: a reopened gallery shows “Applying wallpaper…”
with disabled tiles until it finishes. Failures arrive as a critical `notify-send`
notification and in the shell log. Other process completions are scoped to the opened
view so an old request cannot close or overwrite a newer one.
Utility picker entries use `desktop toggle night-light|vpn|emoji`.

## Picker input safety

Utility selection uses model entries, not raw search input. Commands receive argv arrays.
VPN nodes go to `vpn select` as one exact argument, never regex-based `vpn use`.
Preserve subscription identifiers and server trailing spaces from TSV rows.
Mihomo semantics belong to [Linux host guidance](../../hosts/nix/AGENTS.md).

Shutdown and Reboot invoke `systemctl poweroff` and `systemctl reboot` directly.
Settings tracks the command's exit status so failures remain visible in the launcher and shell log.
Blue-light changes require both process success and an `ok` response.
Emoji uses pinned fully-qualified Unicode data and copies through `wl-copy`.
Generation/revision guards prevent stale process results from changing newer views.

## Nix maintenance entries

Three flat desktop entries open held Foot terminals: `nh os switch`,
`nh os switch --update`, and `nh clean all`. `terminalEntry` takes trusted Desktop
Exec fragments, not runtime user input.

Rebuilds use `nh os switch` and the Git-aware checkout, with nh's default
progress display.
Plain switching uses `--no-update-lock-file`. The update entry updates all inputs before rebuilding
and switching. See [source inclusion and prebuilds](../nix.md#updates-and-prebuilt-systems).
`nh clean all` cleans all profiles and runs garbage collection, keeping one
generation per profile by default.

## Preview safety

Use a separate compositor and D-Bus session for previews. Do not invoke destructive
power actions or change live VPN state. Night-light IPC and screenshot caveats are
in [Hyprland](hyprland.md).
