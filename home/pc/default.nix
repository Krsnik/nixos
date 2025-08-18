{
  inputs,
  system,
  ...
}:
{
  imports = [
    ../common
    {
      _module.args = {
        spicetify = inputs.spicetify;
        wallpaper = inputs.wallpaper.packages.${system}.default;
        doomemacsSource = inputs.doomemacsSource;
      };
    }

    inputs.spicetify.homeManagerModules.default
    inputs.nix-index-database.homeModules.nix-index
    {
      programs.nix-index-database.comma.enable = true;
    }
  ];

  targets.genericLinux.enable = false;

  dconf.settings = {
    "org/gnome/settings-daemon/plugins/power" = {
      sleep-inactive-ac-type = "nothing"; # Automatic suspend/hibernation creates a suspend/hibernation loop
      power-button-action = "suspend";
    };
  };

  programs.obs-studio.autostartReplayBuffer = true;

  home.stateVersion = "23.11";
}
