{ inputs, ... }: {
  flake = {
    nixosModules.secrets = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      sops = {
        age.keyFile = "${config.users.users.kristian.home}/.config/sops/age/keys.txt";
      };
    };
  };
}
