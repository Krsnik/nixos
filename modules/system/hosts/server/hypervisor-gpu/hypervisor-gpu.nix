{
  flake = {
    nixosModules.hypervisor-gpu = {
      networking.hostName = "hypervisor-gpu";
    };
  };
}
