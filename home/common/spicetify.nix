{ pkgs, spicetify, ... }:
let
  spicePkgs = spicetify.legacyPackages.${pkgs.stdenv.hostPlatform.system};
in
{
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
}
