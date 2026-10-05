{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.opencode = { config, osConfig, ... }: {
      programs.opencode = {
        enable = true;

        enableMcpIntegration = true;

        settings = {
          # home-manager's programs.mcp integration drops `oauth`, so restate the entry.
          mcp.logseq = {
            type = "remote";
            inherit (config.programs.mcp.servers.logseq) url oauth;
          };

          plugin = [
            "opencode-models-discovery@latest"
            "@dietrichgebert/ponytail"
          ];

          provider = {
            mistral-devstral = {
              name = "Mistral Devstral (direct)";
              npm = "@ai-sdk/openai-compatible";
              options = {
                baseURL = "https://api.mistral.ai/v1";
                apiKey = "{file:${osConfig.sops.secrets."users/kristian/mistral-api-key".path}}";
                modelsDiscovery = {
                  enabled = true;
                };
              };
              models = {
                "devstral-2512" = {
                  name = "Devstral 2 2512";
                };
              };
            };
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
          sopsFile = self.lib.rootPath "secrets/workstation.sops.yaml";
          owner = config.users.users.kristian.name;
        };
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".local/state/opencode"
          ".local/share/opencode"
        ];
      };
    };
  };
}
