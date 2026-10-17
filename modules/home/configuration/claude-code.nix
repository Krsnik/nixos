{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.claude-code = { pkgs, ... }: {
      imports = [
        self.homeModules.unfree
      ];

      allowedUnfreePackageNames = [
        "claude-code"
      ];

      nixpkgs.overlays = [ inputs.claude-code.overlays.default ];

      # ponytail's hooks are run via `node`
      home.packages = [ pkgs.nodejs ];

      programs.claude-code = {
        enable = true;

        enableMcpIntegration = true;

        plugins = [ inputs.ponytail ];

        settings = {
          # The vscode extension is managed by nix; don't let the CLI install it from the marketplace
          env.CLAUDE_CODE_IDE_SKIP_AUTO_INSTALL = "1";

          permissions = {
            deny = [
              "Read(./.env)"
              "Read(./secrets/**)"
            ];
          };
        };
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        files = [
          ".claude.json"
        ];
        directories = [
          ".claude"
        ];
      };
    };
  };
}
