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
          permissions = {
            deny = [
              "Read(./.env)"
              "Read(./secrets/**)"
            ];
          };
        };
      };
    };

    nixosModules.secrets = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      sops = {
        useSystemdActivation = true;
        secrets."users/kristian/mistral-api-key" = {
          sopsFile = "${self}/secrets/workstation.sops.yaml";
          owner = config.users.users.kristian.name;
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
