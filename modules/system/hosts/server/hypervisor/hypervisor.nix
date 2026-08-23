{
  flake = {
    nixosModules.hypervisor = {
      networking.hostName = "hypervisor";
    };
  };
}
