{
  flake = {
    nixosModules.homebase = {
      networking.hostName = "homebase";
    };
  };
}
