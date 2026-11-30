# Shared Matugen templates

Templates serve Linux `nix` + Darwin `ne`. Source ownership paths below are repository-relative. Read [palette contracts](../../../docs/reference/palettes.md) + applicable [shared operator section](../../../docs/shared.md#spotify-and-wallpaper-colors) before consequential changes.

- Preserve terminal assignment format + colors 0–18, incl. Fastfetch accents 16–18. Inspect both consumers when changing it: Linux OSC delivery in `hosts/nix/modules/home/matugen.nix`, Darwin Ghostty translation in `hosts/ne/modules/home/matugen.nix`. Darwin's independent `wallpaper-theme` must not inherit Linux services or OSC delivery.
- Templates = static sources; generated palettes stay writable, never Home Manager store symlinks. Change templates, not runtime outputs. Linux displays wallpaper before generation, terminal delivery, success recording; keep critical work out of Matugen hooks — hook failures still return success. See [wallpaper ordering](../../../docs/reference/wallpapers.md).
- Keep ANSI hues distinct even on low-chroma wallpapers: palette greys + literal hues. Matugen `base16` = lightness ramp, not chromatic accents; `custom_colors` tone-mapped too. Preserve terminal parser validation (known keys, six hex digits, first duplicate wins, validate before output) + both existing-terminal OSC updates and new-shell init.
- `base16` has own namespace. `set_lightness` absolute, not relative; `set_alpha` requires alpha-capable format like `hex_alpha`. Linux GTK3/GTK4 destinations stay separate template entries. Keep `source_color_index = 0` for noninteractive generation.
- Spotify stays color-only with native layout. Writable XPUI palette needs app restart; never silently restart it. Font/package + shell policy belong to [common guidance](../../AGENTS.md).

When verification authorized, check both host consumers + low-chroma contrast. Host lifecycle changes belong to [Linux](../../../hosts/nix/AGENTS.md) or [Darwin](../../../hosts/ne/AGENTS.md), not shared templates.
