{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.zed = { lib, pkgs, ... }: {
      programs.zed-editor = {
        enable = true;

        package = pkgs.zed-editor;

        extensions = [
          "docker-compose"
          "dockerfile"
          "git-firefly"
          "html"
          "latex"
          "material-icon-theme"
          "nix"
          "rainbow-csv"
          "sql"
          "toml"
          "typos"
          "typst"
          "wgsl"
          "yaml"
          "zig"
        ];

        userKeymaps = [
          {
            bindings = {
              "alt-a" = [
                "editor::ToggleComments"
                { "advance_downwards" = false; }
              ];
              "ctrl-#" = "editor::ToggleInlayHints";
              "alt-q" = "terminal_panel::ToggleFocus";
            };
          }
        ];

        userSettings = {
          # For information on how to configure Zed, see the Zed
          # documentation: https://zed.dev/docs/configuring-zed

          # To see all of Zed's default settings without changing your
          # custom settings, run `zed: open default settings` from the
          # command palette (cmd-shift-p / ctrl-shift-p)

          # Editor Behaviour #
          telemetry = {
            diagnostics = false;
            metrics = false;
          };

          assistant = {
            version = "2";
            default_model = {
              provider = "anthropic";
              model = "claude-3-5-sonnet-latest";
            };
          };

          inlay_hints.enabled = true;

          # Lanfuage Support #
          lsp = {
            "rust-analyzer".binary.path = "${lib.getExe pkgs.rust-analyzer}";
            "nixd".binary.path = "${lib.getExe pkgs.nixd}";
            "nil" = {
              binary.path = "${lib.getExe pkgs.nil}";
              settings = {
                # Automatically run `nix flake archive` when necessary.
                nix.flake.autoArchive = true;

                formatting.command = [ "${lib.getExe pkgs.nixfmt}" ];
              };
            };
            "taplo".binary = {
              path = "${lib.getExe pkgs.taplo}";
              arguments = [
                "lsp"
                "stdio"
              ];
            };
            "pyright".binary = {
              path = "${lib.getExe pkgs.pyright}";
              arguments = [ "--stdio" ];
            };
            "zls".binary.path = "${lib.getExe pkgs.zls}";
            "pylsp".binary.path = "${lib.getExe pkgs.python312Packages.python-lsp-server}";
            "yaml-language-server".binary = {
              path = "${lib.getExe pkgs.yaml-language-server}";
              arguments = [ "--stdio" ];
            };
            "tinymist" = {
              binary.path = "${lib.getExe pkgs.tinymist}";
              initialization_options = {
                exportPdf = "onSave";
                outputPath = "$root/$name";
              };
            };
            "typos" = {
              binary.path = "${lib.getExe pkgs.typos-lsp}";
              initialization_options = {
                # Path to your typos config file, .typos.toml by default.
                config = ".typos.toml";
                # Diagnostic severity within Zed. "Error" by default, can be:
                # "Error", "Hint", "Information", "Warning"
                diagnosticSeverity = "Error";
                # Minimum logging level for the LSP, displayed in Zed's logs. "info" by default, can be:
                # "debug", "error", "info", "off", "trace", "warn"
                logLevel = "info";
                # Traces the communication between ZED and the language server. Recommended for debugging only. "off" by default, can be:
                # "messages", "off", "verbose"
                trace.server = "off";
              };
            };
          };

          load_direnv = "shell_hook"; # tell zed to use direnv and direnv can use a flake.nix environment.

          # Theming #
          # TODO
          # https://github.com/zed-industries/zed/issues/18982
          # buffer_font_family = "FiraCode Nerd Font Mono";

          ui_font_size = 18;
          buffer_font_size = 18;

          theme = {
            mode = "system";
            light = "One Light";
            dark = "Andromeda";
          };

          icon_theme = "Material Icon Theme";
        };
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".local/share/zed"
        ];
      };
    };
  };
}
