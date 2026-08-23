{ inputs, ... }: {
  imports = [
    inputs.nix-topology.flakeModule
  ];

  flake = {
    nixosModules.topology = {
      imports = [
        inputs.nix-topology.nixosModules.default
      ];
    };
  };
}
