{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.spicetify = { config, pkgs, ... }: {
      imports = [
        inputs.spicetify.homeManagerModules.default
        self.homeModules.unfree
      ];

      allowedUnfreePackages = [
        config.programs.spicetify.spotifyPackage
      ];

      programs.spicetify =
        let
          spicetifyPkgs = inputs.spicetify.legacyPackages.${pkgs.stdenv.hostPlatform.system};
        in
        {
          enable = true;

          theme = spicetifyPkgs.themes.text;
          colorScheme = "CatppuccinLatte";

          enabledExtensions = with spicetifyPkgs.extensions; [
            shuffle # shuffle+ (special characters are sanitized out of ext names)
            groupSession
            wikify
            playlistIntersection
            phraseToPlaylist
          ];
        };
    };
  };
}
