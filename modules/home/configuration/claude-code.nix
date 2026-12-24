{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.claude-code =
      { pkgs, ... }:
      let
        name = "AI Agent";
        email = "ai@krsnik.at";
      in
      {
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

          plugins = {
            ponytail = inputs.ponytail;
          };

          settings = {
            model = "opus"; # alias: always the newest Opus

            # The vscode extension is managed by nix; don't let the CLI install it from the marketplace
            env = {
              CLAUDE_CODE_IDE_SKIP_AUTO_INSTALL = "1";

              # Claude commits as the bot account `ai`, unsigned, so its commits never pass as mine
              GIT_AUTHOR_NAME = name;
              GIT_AUTHOR_EMAIL = email;
              GIT_COMMITTER_NAME = name;
              GIT_COMMITTER_EMAIL = email;
              # overrides `signing.signByDefault` from git.nix for Claude's processes only
              GIT_CONFIG_COUNT = "1";
              GIT_CONFIG_KEY_0 = "commit.gpgsign";
              GIT_CONFIG_VALUE_0 = "false";
            };

            permissions = {
              deny = [
                "Read(./.env)"
                "Read(./secrets/**)"
              ];
            };
          };
        };

        # jj ignores the GIT_* variables, so give it the same identity in Claude's processes (recognised by the env above).
        programs.jujutsu.settings."--scope" = [
          {
            "--when".environments = [ "GIT_AUTHOR_EMAIL=${email}" ];
            user = { inherit name email; };
            signing.behavior = "drop";
          }
        ];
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
