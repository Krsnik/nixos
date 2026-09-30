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
