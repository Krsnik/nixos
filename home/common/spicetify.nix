{
  pkgs,
  spicetify,
  ...
}: let
  spicePkgs = spicetify.legacyPackages.${pkgs.system};
in {
  programs.spicetify = {
    enable = false;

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
}
