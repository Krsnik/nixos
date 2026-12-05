{
  flake = {
    nixosModules.pc = {
      networking.hostName = "pc";
    };
  };
}
