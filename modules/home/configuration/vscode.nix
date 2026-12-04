{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.vscode =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        imports = [
          self.homeModules.unfree
        ];

        allowedUnfreePackageNames = [
          "vscode"
          "vscode-extension-anthropic-claude-code"
        ];

        nixpkgs.overlays = [
          inputs.nur.overlays.default
          inputs.vscode-extensions.overlays.default
          inputs.claude-code.overlays.default
        ];

        programs.vscode = {
          enable = true;

          profiles.default = {

            enableUpdateCheck = false;
            enableExtensionUpdateCheck = false;

            keybindings = [
              {
                key = "alt+a";
                command = "editor.action.commentLine";
                when = "editorTextFocus && !editorReadonly";
              }
            ];

            # This will only yield extensions that are compatible with the installed version of vscode
            extensions =
              with (pkgs.forVSCodeVersion config.programs.vscode.package.version).vscode-marketplace-release; [
                # Meta Development #
                mkhl.direnv

                # Python #
                ms-python.python
                ms-python.debugpy
                ms-python.pylint
                ms-python.autopep8

                # Other Languages #
                jnoortheen.nix-ide
                ziglang.vscode-zig
                redhat.java
                slevesque.shader
                ph0enixkm.amber-language
                ms-vscode.hexeditor
                rust-lang.rust-analyzer
                kchanqvq.olive # Common LISP

                # Config/Data Format #
                repreng.csv
                tamasfe.even-better-toml

                # Markup #
                davidanson.vscode-markdownlint
                takumii.markdowntable
                myriad-dreamin.tinymist
                james-yu.latex-workshop

                # Spell Checker #
                streetsidesoftware.code-spell-checker
                streetsidesoftware.code-spell-checker-german

                # JSON Formatter #
                clemenspeters.format-json

                # Svelte #
                svelte.svelte-vscode

                # Godot #
                geequlim.godot-tools

                # Misc #
                hediet.vscode-drawio

                # SOPS #
                javierlopez.simple-sops

                # Just #
                nefrob.vscode-just-syntax

                # Claude Code #
                anthropic.claude-code
              ];

            userSettings = {
              ###################
              # VSCode Settings #
              ###################
              "workbench.colorTheme" = "Dark 2026";

              "git.enableCommitSigning" = true;

              "window.menuBarVisibility" = "toggle";
              "extensions.ignoreRecommendations" = true;

              "editor.formatOnSave" = true;
              "editor.formatOnSaveMode" = "modificationsIfAvailable";
              "editor.fontFamily" = "'FiraCode Nerd Font'";
              "editor.fontLigatures" = true;
              "editor.minimap.enabled" = false;

              "terminal.integrated.profiles.linux" = {
                "bash" = {
                  "path" = lib.getExe pkgs.bashInteractive;
                  "args" = [ ];
                };
              };
              "terminal.integrated.defaultProfile.linux" = "bash";
              "terminal.integrated.stickyScroll.enabled" = false;

              #####################
              # Language Settings #
              #####################

              "[nix]" = {
                "editor.formatOnSave" = true;
                "editor.formatOnSaveMode" = "file"; # modificationsIfAvailable does not work
              };

              "[python]" = {
                "editor.formatOnSave" = true;
                "editor.formatOnSaveMode" = "modificationsIfAvailable";
                "editor.defaultFormatter" = "ms-python.autopep8";
              };

              "[javascript]" = {
                "editor.formatOnSave" = true;
                "editor.formatOnSaveMode" = "modificationsIfAvailable";
              };

              "[typescript]" = {
                "editor.formatOnSave" = true;
                "editor.formatOnSaveMode" = "modificationsIfAvailable";
              };

              "[latex]" = {
                "editor.formatOnSave" = true;
                "editor.formatOnSaveMode" = "file"; # modificationsIfAvailable does not work
              };

              "[toml]" = {
                "editor.formatOnSave" = true;
                "editor.formatOnSaveMode" = "modificationsIfAvailable";
              };

              "[c]" = {
                "editor.formatOnSave" = true;
                "editor.formatOnSaveMode" = "modificationsIfAvailable";
              };

              "[cpp]" = {
                "editor.formatOnSave" = true;
                "editor.formatOnSaveMode" = "modificationsIfAvailable";
              };

              ######################
              # Extension Settings #
              ######################

              # Direnv #
              "direnv.path.executable" = lib.getExe pkgs.direnv;

              # Nix #
              "nix.enableLanguageServer" = true;
              "nix.serverPath" = lib.getExe pkgs.nil;
              "nix.serverSettings" = {
                nil.formatting.command = [ (lib.getExe pkgs.nixfmt) ];
              };

              # Zig #
              "zig.path" = "zig";
              "zig.zls.path" = "zls";

              # Java #
              "redhat.telemetry.enabled" = false;
              "java.jdt.ls.java.home" = pkgs.jdk21_headless;

              # LaTeX #
              "latex-workshop.latex.outDir" = "%DIR%/out";

              # Spell Checker #
              "cSpell.language" = "en,de-de";

              # Svelte #
              "svelte.enable-ts-plugin" = true;

              # Godot #
              "godotTools.editorPath.godot4" = lib.getExe pkgs.godot;

              # Common Lisp (OLIVE) #
              "olive.lispCommand" = lib.getExe pkgs.sbcl;

              # Claude Code #
              "claudeCode.claudeProcessWrapper" = lib.getExe pkgs.claude-code;
              "claudeCode.preferredLocation" = "panel";
              "claudeCode.hideOnboarding" = true;

              # Extensions are managed by nix; a gallery install replaces the whole extensions dir
              # 1.125 replaced the boolean with "on"/"off"; a stale value gets migrated and VS Code fails writing it back.
              "extensions.autoUpdate" =
                if lib.versionAtLeast config.programs.vscode.package.version "1.125" then "off" else false;
              "extensions.autoCheckUpdates" = false;
            };
          };
        };
      };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".config/Code/User"
          ".vscode-shared" # trusted folders + recently opened (VS Code >= 1.119)
        ];
      };
    };
  };
}
