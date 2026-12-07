# Linux shell and theme assets (`nix`)

Static assets for host `nix`; deployment/services live in `hosts/nix/modules/home/{quickshell,matugen,desktop-tools}.nix` ([module guidance](../../modules/home/AGENTS.md)).

- Edit templates/sources only; keep generated palettes (`hypr/scheme/current.lua`, `quickshell/colors.json`, GTK/Qt/terminal outputs) writable. `~/.config/hypr` is a live out-of-store symlink; QML is store-deployed with restart trigger.
- Shared terminal/btop/Spotify/LazyVim templates live in `common/dotfiles/matugen/templates/` ([shared matugen guidance](../../../../common/dotfiles/matugen/AGENTS.md), [palettes reference](../../../../docs/reference/palettes.md)).
- Keep wallpaper apply order (display → Matugen → OSC → state record) outside Matugen hooks ([wallpapers reference](../../../../docs/reference/wallpapers.md)).
- Keep `bibata-cursors` (`hosts/nix/home.nix`) aligned with `hypr/variables.lua`.
- Isolate visual/shell previews ([preview isolation](../../../../docs/reference/quickshell.md#preview-isolation)).
- Subtree rules: [quickshell/AGENTS.md](quickshell/AGENTS.md) · [hypr/AGENTS.md](hypr/AGENTS.md).
