{ inputs, self, ... }: {
  flake = {
    nixosModules.secrets = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      sops = {
        defaultSopsFile = "${self}/secrets/workstation.sops.yaml";
        age.keyFile = "${config.users.users.kristian.home}/.config/sops/age/keys.txt";
      };

      sops.secrets = {
        "test" = {
          owner = config.users.users.kristian.name;
        };
      };
    };
  };
}
