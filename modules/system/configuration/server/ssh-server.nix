{ inputs, self, ... }: {
  flake = {
    nixosModules.ssh-server = { config, lib, ... }: {
      services.openssh = {
        enable = true;
        openFirewall = true;
        settings = {
          PasswordAuthentication = false; # require public key authentication for better security
          PermitRootLogin = lib.mkForce "no";
        };
      };

      services.fail2ban = {
        enable = config.services.openssh.enable;

        bantime = "10m";
        # Our own networks, plus the other private ranges.
        ignoreIP = self.inventory.privateSubnets ++ [
          "172.16.0.0/12"
          "192.168.0.0/16"
        ];
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist" = {
        directories = [
          "/etc/ssh"
        ];
      };
    };
  };
}
