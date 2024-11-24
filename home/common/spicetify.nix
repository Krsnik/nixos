{
  pkgs,
  spicetify,
  ...
}: let
  spicePkgs = spicetify.legacyPackages.${pkgs.system};
in {
  programs.spicetify = {
    enable = true;

    spicetifyPackage = pkgs.unstable.spicetify-cli; # See: https://github.com/Gerg-L/spicetify-nix/issues/238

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
