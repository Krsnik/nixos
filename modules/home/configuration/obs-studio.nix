{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.obs-studio =
      { pkgs, ... }:
      {
        programs.obs-studio = {
          enable = true;

          plugins = with pkgs.obs-studio-plugins; [
            obs-source-record
          ];
        };
      };
  };
}
