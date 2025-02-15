{pkgs, ...}: {
  programs.zed-editor = {
    enable = true;

    package = pkgs.unstable.zed-editor;

    extensions = ["nix" "toml" "git-firefly" "zig" "vscode-dark-modern"];

    userKeymaps = [
      {
        bindings = {
          "alt-a" = ["editor::ToggleComments" {"advance_downwards" = false;}];
        };
      }
    ];

    userSettings = {
      telemetry = {
        diagnostics = false;
        metrics = false;
      };

      lsp = {
        "rust-analyzer".binary.path = "${pkgs.rust-analyzer}/bin/rust-analyzer";
        "nixd".binary.path = "${pkgs.nixd}/bin/nixd";
        "nil" = {
          binary.path = "${pkgs.nil}/bin/nil";
          settings = {
            # Automatically run `nix flake archive` when necessary.
            nix.flake.autoArchive = true;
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

      theme = {
        mode = "system";
        light = "One Light";
        dark = "VSCode Dark Modern";
      };
    };
  };
}
