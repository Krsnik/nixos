{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.jj = { config, ... }: {
      programs.jujutsu = {
        enable = true;

        settings = {
          inherit (config.programs.git.settings) user;
          signing = {
            behavior = "own";
            backend = "gpg";
            inherit (config.programs.git.signing) key;
          };
        };
      };
    };
  };
}
