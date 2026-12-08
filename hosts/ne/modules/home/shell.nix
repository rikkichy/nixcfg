{ config, ... }:

{
  programs.fish.shellInit = ''
    set -gx HOMEBREW_PREFIX "/opt/homebrew"
    set -gx HOMEBREW_CELLAR "/opt/homebrew/Cellar"
    set -gx HOMEBREW_REPOSITORY "/opt/homebrew"
    fish_add_path --global --path --move /opt/homebrew/bin /opt/homebrew/sbin
    if test -n "$MANPATH[1]"
      set -gx MANPATH "" $MANPATH
    end
    if not contains "/opt/homebrew/share/info" $INFOPATH
      set -gx INFOPATH "/opt/homebrew/share/info" $INFOPATH
    end
    fish_add_path --global --path --move ${config.home.profileDirectory}/bin
    set -gx BUN_INSTALL "$HOME/.bun"
    fish_add_path --global --path "$BUN_INSTALL/bin"
  '';
}
