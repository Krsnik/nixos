{
  inputs,
  system,
  ...
}: {
  imports = [
    ../common
    {
      _module.args = {
        spicetify = inputs.spicetify;
        wallpaper = inputs.wallpaper.packages.${system}.default;
        libs = import ../../libs;
      };
    }

    inputs.impermanence.nixosModules.home-manager.impermanence
    inputs.spicetify.homeManagerModules.default
    inputs.nur.nixosModules.nur
    inputs.nix-index-database.hmModules.nix-index
    {
      programs.nix-index-database.comma.enable = true;
    }
  ];

  targets.genericLinux.enable = false;

  dconf.settings = {
    "org/gnome/settings-daemon/plugins/power" = {
      sleep-inactive-ac-type = "suspend";
      power-button-action = "hibernate";
    };
  };

  programs.obs.autostart = false;

  home.stateVersion = "23.11";
}
