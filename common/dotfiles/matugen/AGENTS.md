# Shared Matugen templates

Serves Linux `nix` and Darwin `ne`. Read [docs/reference/palettes.md](../../../docs/reference/palettes.md) before editing.

- Preserve `terminal-colors.conf` `key=hex` format and colors 0–18 (incl. Fastfetch 16–18); inspect both consumers (`hosts/nix/modules/home/matugen.nix` OSC delivery and `hosts/ne/modules/home/matugen.nix` Ghostty translation).
- Edit templates only; keep generated outputs writable. Keep ANSI hues literal alongside `base16` greys (`base16` is a lightness ramp and `custom_colors` tone-map).
- `base16` uses `{{base16.*}}`; `set_lightness` is absolute; `set_alpha` requires `hex_alpha`; Linux GTK3/GTK4 stay separate entries; keep `source_color_index = 0` and critical steps outside Matugen hooks.
- Keep Spotify color-only with native layout.
