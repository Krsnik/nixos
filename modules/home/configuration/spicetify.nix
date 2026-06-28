{ inputs, ... }:
{
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.spicetify =
      { pkgs, ... }:
      let
        spicePkgs = inputs.spicetify.legacyPackages.${pkgs.stdenv.hostPlatform.system};
      in
      {
        imports = [
          inputs.spicetify.homeManagerModules.default
        ];

        programs.spicetify = {
          enable = true;

          theme = spicePkgs.themes.text;
          colorScheme = "CatppuccinLatte";

          enabledExtensions = with spicePkgs.extensions; [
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
