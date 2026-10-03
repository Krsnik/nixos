{ inputs, self, ... }: {
  flake = {
    nixosModules.users = { config, ... }: {
      users = {
        mutableUsers = false;

        users."kristian" = {
          isNormalUser = true;
          description = "Kristian";
          hashedPasswordFile = config.sops.secrets."users/kristian/hashed-password".path;
          openssh.authorizedKeys.keys = [
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOOJdNsrWZBhwsDBNUwUlMy+po/TzaKYIGHdYagRajK2"
          ];
          extraGroups = [
            "networkmanager"
            "wheel"
          ];
        };
      };
    };

    nixosModules.secrets = {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      sops = {
        useSystemdActivation = true;
        secrets."users/kristian/hashed-password" = {
          # NOTE (see: https://github.com/Mic92/sops-nix#setting-a-users-password)
          # sops-nix has to run after NixOS creates users (in order to specify what users own a secret).
          # This means that it's not possible to set users.users.<name>.hashedPasswordFile to any secrets managed by sops-nix.
          # To work around this issue, it's possible to set neededForUsers = true in a secret.
          # This will cause the secret to be decrypted to /run/secrets-for-users instead of /run/secrets before NixOS creates users.
          # As users are not created yet, it's not possible to set an owner for these secrets.
          neededForUsers = true;
          sopsFile = self.lib.rootPath "secrets/workstation.sops.yaml";
        };
      };
    };
  };
}
