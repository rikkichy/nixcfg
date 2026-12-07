{
  config,
  osConfig,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  bun = lib.getExe pkgs.bun;
  git = lib.getExe pkgs.git;
  psBin = if pkgs.stdenv.hostPlatform.isDarwin then "/bin/ps" else "${pkgs.procps}/bin/ps";

  nixcfgPlugin = pkgs.runCommandLocal "agy-plugin-nixcfg" { } ''
    mkdir -p "$out/rules" "$out/skills"
    cp ${
      pkgs.writeText "plugin.json" (
        builtins.toJSON {
          name = "nixcfg";
          displayName = "nixcfg Host Environment";
          version = "1.0.0";
          description = "Host identity and resource rules, custom skills, execution-context SessionStart hook, public-IP/VPN PreToolUse guard, nixcfg doc-check Stop hook, and system_load MCP server.";
        }
      )
    } "$out/plugin.json"
    found=0
    for skill in "${../dotfiles/antigravity/skills}"/*; do
      if [ -f "$skill/SKILL.md" ]; then
        cp -a "$skill" "$out/skills/$(basename "$skill")"
        found=$((found + 1))
      fi
    done
    [ "$found" -gt 0 ]
    cp ${
      pkgs.writeText "hooks.json" (
        builtins.toJSON {
          nixcfg-execution.SessionStart = [
            {
              type = "command";
              command = "${bun} ${../dotfiles/antigravity/hooks/nixcfg-execution.ts}";
              timeout = 10;
            }
          ];
          nixcfg-public-ip-vpn-guard.PreToolUse = [
            {
              matcher = "run_command";
              hooks = [
                {
                  type = "command";
                  command = "${bun} ${../dotfiles/antigravity/hooks/public-ip.ts}";
                  timeout = 10;
                }
              ];
            }
          ];
          nixcfg-doc-check.Stop = [
            {
              type = "command";
              command = "GIT_BIN=${git} ${bun} ${../dotfiles/antigravity/hooks/doc-check.ts}";
              timeout = 10;
            }
          ];
        }
      )
    } "$out/hooks.json"
    cp ${
      pkgs.writeText "mcp_config.json" (
        builtins.toJSON {
          mcpServers.system-load = {
            command = bun;
            args = [ "${../dotfiles/antigravity/mcp/system-load-server.ts}" ];
            env.PS_BIN = psBin;
          };
        }
      )
    } "$out/mcp_config.json"
    cp ${
      pkgs.writeText "AGENTS.md" ''
        ${builtins.readFile ../dotfiles/antigravity/rules/efficient-development.md}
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

        ---

        # Resource-heavy work

        Before resource-heavy work (video/image processing, ML inference, large builds, benchmarks,
        parallel jobs): must call `system_load`, size work to its readout.
      ''
    } "$out/rules/AGENTS.md"
  '';

  mattpocockPlugin = pkgs.runCommandLocal "agy-plugin-mattpocock-skills" { } ''
    mkdir -p "$out/skills"
    cp ${
      pkgs.writeText "plugin.json" (
        builtins.toJSON {
          name = "mattpocock-skills";
          displayName = "Matt Pocock Skills";
          version = inputs.mattpocock-skills.shortRev or "0.0.0";
          description = "Engineering and productivity agent skills from mattpocock/skills.";
          author = {
            name = "Matt Pocock";
            url = "https://www.aihero.dev";
          };
          homepage = "https://github.com/mattpocock/skills";
          repository = "https://github.com/mattpocock/skills";
        }
      )
    } "$out/plugin.json"
    cp "${inputs.mattpocock-skills}/LICENSE" "$out/LICENSE"
    found=0
    for skill in "${inputs.mattpocock-skills}"/skills/*/*; do
      if [ -f "$skill/SKILL.md" ]; then
        cp -a "$skill" "$out/skills/$(basename "$skill")"
        found=$((found + 1))
      fi
    done
    [ "$found" -gt 0 ]
  '';

  impeccablePlugin = pkgs.runCommandLocal "agy-plugin-impeccable" { } ''
    mkdir -p "$out/skills"
    cp ${
      pkgs.writeText "plugin.json" (
        builtins.toJSON {
          name = "impeccable";
          displayName = "Impeccable";
          version = inputs.impeccable.shortRev or "0.0.0";
          description = "Frontend design fluency skill pack from pbakaus/impeccable.";
          author = {
            name = "Paul Bakaus";
            url = "https://impeccable.style";
          };
          homepage = "https://impeccable.style";
          repository = "https://github.com/pbakaus/impeccable";
        }
      )
    } "$out/plugin.json"
    cp "${inputs.impeccable}/LICENSE" "$out/LICENSE"
    cp "${inputs.impeccable}/NOTICE.md" "$out/NOTICE.md"
    cp -a "${inputs.impeccable}/.gemini/skills/impeccable" "$out/skills/impeccable"
  '';

  ponytailPlugin = pkgs.runCommandLocal "agy-plugin-ponytail" { } ''
    mkdir -p "$out/skills"
    cp ${
      pkgs.writeText "plugin.json" (
        builtins.toJSON {
          name = "ponytail";
          displayName = "Ponytail";
          version = inputs.ponytail.shortRev or "0.0.0";
          description = "Minimalist YAGNI coding skills from DietrichGebert/ponytail.";
          author = {
            name = "Dietrich Gebert";
            url = "https://github.com/DietrichGebert";
          };
          homepage = "https://github.com/DietrichGebert/ponytail";
          repository = "https://github.com/DietrichGebert/ponytail";
        }
      )
    } "$out/plugin.json"
    cp "${inputs.ponytail}/LICENSE" "$out/LICENSE"
    found=0
    for skill in "${inputs.ponytail}"/skills/*; do
      if [ -f "$skill/SKILL.md" ]; then
        cp -a "$skill" "$out/skills/$(basename "$skill")"
        found=$((found + 1))
      fi
    done
    [ "$found" -gt 0 ]
  '';
in
{
  home.packages = [ pkgs.antigravity-cli ];

  home.file = {
    ".gemini/config/plugins/nixcfg" = {
      source = nixcfgPlugin;
      recursive = true;
    };
    ".gemini/config/plugins/mattpocock-skills" = {
      source = mattpocockPlugin;
      recursive = true;
    };
    ".gemini/config/plugins/impeccable" = {
      source = impeccablePlugin;
      recursive = true;
    };
    ".gemini/config/plugins/ponytail" = {
      source = ponytailPlugin;
      recursive = true;
    };
  };
}
