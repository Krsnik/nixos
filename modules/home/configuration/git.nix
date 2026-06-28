{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.git = {
      programs.git =
        let
          user = {
            name = "Kristian Krsnik";
            email = "git@krsnik.at";
          };
        in
        {
          enable = true;

          settings = {
            inherit user;

            init.defaultBranch = "main";
          };

          lfs.enable = true;

          signing = {
            key = user.email;
            signByDefault = true;
          };
        };
    };
  };
}
