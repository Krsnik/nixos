{
  inputs,
  system,
}:
{ ... }:
{
  _module.args = {
    spicetify = inputs.spicetify;
    wallpaper = inputs.wallpaper.packages.${system}.default;
    doomemacsSource = inputs.doomemacsSource;
  };
}
