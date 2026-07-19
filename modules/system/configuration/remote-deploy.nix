args: {
  flake = {
    nixosModules.remote-deploy = { config, ... }: {
      imports = [
        args.config.flake.nixosModules.ssh-server
      ];

      # System user for SSH access
      users.users.admin = {
        isNormalUser = true;
        description = "Administrative SSH account";
        extraGroups = [ "wheel" ];
        openssh.authorizedKeys.keys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOOJdNsrWZBhwsDBNUwUlMy+po/TzaKYIGHdYagRajK2"
        ];
      };

      security.sudo.extraRules = [
        {
          users = [ config.users.users.admin.name ];
          commands = [
            {
              command = "ALL";
              options = [ "NOPASSWD" ];
            }
          ];
        }
      ];

      nix.settings = {
        trusted-users = [
          "root"
          "@wheel"
        ];
        experimental-features = [
          "nix-command"
          "flakes"
        ];
      };
    };
  };
}
