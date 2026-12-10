{
  config,
  osConfig,
  inputs,
  lib,
  pkgs,
  nixcfgPath,
  ...
}:
let
  tooling = import ./language-servers.nix {
    inherit
      lib
      pkgs
      osConfig
      nixcfgPath
      ;
  };

  omp = pkgs.writeShellScriptBin "omp" ''
    exec ${lib.getExe pkgs.bun} x --bun --package @oh-my-pi/pi-coding-agent@latest omp --config ${../../.omp/config.yml} "$@"
  '';

  ompSkills = pkgs.runCommandLocal "omp-skills" { } ''
    mkdir -p "$out"

    found=0
    for skill in "${../dotfiles/omp/skills}"/*; do
      if [ -f "$skill/SKILL.md" ]; then
        cp -a "$skill" "$out/$(basename "$skill")"
        found=$((found + 1))
      fi
    done
    [ "$found" -gt 0 ]

    found=0
    for skill in "${inputs.mattpocock-skills}"/skills/*/*; do
      if [ -f "$skill/SKILL.md" ]; then
        cp -a "$skill" "$out/$(basename "$skill")"
        found=$((found + 1))
      fi
    done
    [ "$found" -gt 0 ]

    cp -a "${inputs.impeccable}/.omp/skills/impeccable" "$out/impeccable"

    found=0
    for skill in "${inputs.ponytail}"/skills/*; do
      if [ -f "$skill/SKILL.md" ]; then
        cp -a "$skill" "$out/$(basename "$skill")"
        found=$((found + 1))
      fi
    done
    [ "$found" -gt 0 ]
  '';

  ompLicenses = pkgs.runCommandLocal "omp-licenses" { } ''
    mkdir -p "$out"
    cp "${inputs.mattpocock-skills}/LICENSE" "$out/mattpocock-skills-LICENSE"
    cp "${inputs.impeccable}/LICENSE" "$out/impeccable-LICENSE"
    cp "${inputs.impeccable}/NOTICE.md" "$out/impeccable-NOTICE.md"
    cp "${inputs.ponytail}/LICENSE" "$out/ponytail-LICENSE"
  '';
in
{
  home.packages = [ omp ];

  programs.fish = {
    shellInit = lib.mkAfter ''
      fish_add_path --global --path --move ${omp}/bin
    '';
    shellAbbrs = {
      pic = "omp --continue";
      pir = "omp --resume";
    };
  };

  home.file = {
    ".omp/agent/rules/nixcfg-host.md".text = ''
      ---
      alwaysApply: true
      ---
      # Local configured identity

      - Local configured host: ${osConfig.networking.hostName} (${pkgs.stdenv.hostPlatform.system})
      - Configured primary user: ${config.home.username}
      - Configuration model: ${
        if pkgs.stdenv.hostPlatform.isDarwin then "nix-darwin" else "NixOS"
      } + Home Manager
      - Configured desktop: ${
        if pkgs.stdenv.hostPlatform.isDarwin then
          "macOS desktop"
        else if osConfig.programs.hyprland.enable then
          "Hyprland (Wayland)"
        else
          "none"
      }

      These values identify the local installed Nix configuration, not the current
      process user, session working directory or a remote SSH target. Verify live
      identity when an operation depends on it.
    '';

    ".omp/agent/rules/efficient-development.md".source = ../dotfiles/omp/rules/efficient-development.md;

    ".omp/agent/AGENTS.md".text = ''
      Before resource-heavy work (video/image processing, ML inference, large builds, benchmarks,
      parallel jobs): must call `system_load`, size work to its readout.
    '';

    ".omp/agent/extensions/nixcfg-execution.js".source = ../dotfiles/omp/nixcfg-execution.js;
    ".omp/agent/extensions/larp.js".source = ../dotfiles/omp/larp.js;
    ".omp/agent/extensions/public-ip.js".source = ../dotfiles/omp/public-ip.js;
    ".omp/agent/extensions/system-load.js".source = ../dotfiles/omp/system-load.js;
    ".omp/agent/extensions/doc-check.js".source = ../dotfiles/omp/doc-check.js;

    ".omp/agent/skills" = {
      source = ompSkills;
      recursive = true;
    };

    ".omp/agent/licenses" = {
      source = ompLicenses;
      recursive = true;
    };

    ".omp/agent/lsp.json".text = builtins.toJSON {
      servers =
        lib.mapAttrs (
          _: server:
          server
          // {
            settings = server.settings or { };
          }
        ) tooling.servers
        // {
          nil.disabled = true;
          pyright.disabled = true;
          pylsp.disabled = true;
          ty.disabled = true;
          typescript-native.disabled = true;
        };
    };
  };
}
