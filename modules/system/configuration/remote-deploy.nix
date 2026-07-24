args: {
  flake = {
    nixosModules.remote-deploy = { config, pkgs, ... }: {
      imports = [
        args.config.flake.nixosModules.ssh-server
      ];

      # System user for SSH access
      users = {
        users.admin = {
          isSystemUser = true;
          description = "Administrative SSH account";
          group = config.users.groups.admin.name;
          extraGroups = [ config.users.groups.wheel.name ];
          shell = pkgs.bashInteractive;
          openssh.authorizedKeys.keys = [
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOOJdNsrWZBhwsDBNUwUlMy+po/TzaKYIGHdYagRajK2"
          ];
        };
        groups.admin = { };
      };

      security.sudo = {
        enable = true;
        execWheelOnly = true;
        extraRules = [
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
      };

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
