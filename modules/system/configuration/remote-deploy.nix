{ self, ... }: {
  flake = {
    nixosModules.remote-deploy = { config, pkgs, ... }: {
      imports = [
        self.nixosModules.ssh-server
      ];

      # System user for SSH access
      users = {
        users.admin = {
          isSystemUser = true;
          description = "Administrative SSH account";
          group = config.users.groups.admin.name;
          extraGroups = [ config.users.groups.wheel.name ];
          shell = pkgs.bashInteractive;
          openssh.authorizedKeys.keys = self.inventory.authorizedKeys;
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
