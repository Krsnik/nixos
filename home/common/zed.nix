{pkgs, ...}: {
  programs.zed-editor = {
    enable = true;

    package = pkgs.unstable.zed-editor;

    extensions = ["nix" "toml" "git-firefly" "zig" "material-icon-theme"];

    userKeymaps = [
      {
        bindings = {
          "alt-a" = ["editor::ToggleComments" {"advance_downwards" = false;}];
          "ctrl-#" = "editor::ToggleInlayHints";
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
          provider = "zed.dev";
          model = "claude-3-5-sonnet-latest";
        };
      };

      inlay_hints.enabled = true;

      # Lanfuage Support #
      lsp = {
        "rust-analyzer".binary.path = "${pkgs.rust-analyzer}/bin/rust-analyzer";
        "nixd".binary.path = "${pkgs.nixd}/bin/nixd";
        "nil" = {
          binary.path = "${pkgs.nil}/bin/nil";
          settings = {
            # Automatically run `nix flake archive` when necessary.
            nix.flake.autoArchive = true;

            formatting.command = ["${pkgs.alejandra}/bin/alejandra"];
          };
        };
        "taplo".binary = {
          path = "${pkgs.taplo}/bin/taplo";
          arguments = ["lsp" "stdio"];
        };
        "pyright".binary = {
          path = "${pkgs.pyright}/bin/pyright-langserver";
          arguments = ["--stdio"];
        };
        "zls".binary.path = "${pkgs.zls}/bin/zls";
        "pylsp".binary.path = "${pkgs.python312Packages.python-lsp-server}/bin/pylsp";
      };

      load_direnv = "shell_hook"; # tell zed to use direnv and direnv can use a flake.nix enviroment.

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
}
