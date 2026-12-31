{ inputs, self, ... }: {
  flake = {
    homeModules.logseq = { pkgs, ... }: {
      imports = [
        inputs.logseq.homeModules.logseq
      ];

      programs.logseq = {
        enable = true;
        autostart = true;
        # Pointed at our instance (modules/packages/logseq.nix).
        package = self.packages.${pkgs.stdenv.hostPlatform.system}.logseq;
        # Settings not declared here stay as set in the app.
        plugins = self.lib.logseqPlugins pkgs;
      };

      programs.mcp = {
        enable = true;
        servers.logseq = {
          url = "${(self.lib.configOf "logseq").services.logseq-sync-worker.publicUrl}/mcp";
          # Keycloak's public `logseq` client; its redirectUris allow this callback port (keycloak.nix).
          oauth = {
            clientId = "logseq";
            callbackPort = 47111;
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
          "logseq"
          ".logseq"
          ".config/Logseq"
        ];
      };
    };
  };
}
