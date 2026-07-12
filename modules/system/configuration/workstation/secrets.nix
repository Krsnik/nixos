{ inputs, ... }: {
  flake = {
    nixosModules.secrets = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      sops = {
        # NOTE (see: https://github.com/Mic92/sops-nix#setting-a-users-password)
        # If you are using Impermanence, the key used for secret decryption must be in a persisted directory, loaded early enough during boot.
        age.keyFile = "/persist${config.users.users.kristian.home}/.config/sops/age/keys.txt";
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".config/sops"
        ];
      };
    };
  };
}
