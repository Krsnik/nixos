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

        mcpServers.logseq = {
          type = "http";
          url = "https://sync.notes.krsnik.at/mcp";
          # Keycloak's public `logseq` client; its redirectUris allow this callback port (keycloak.nix).
          oauth = {
            clientId = "logseq";
            callbackPort = 47111;
          };
        };

        settings = {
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
