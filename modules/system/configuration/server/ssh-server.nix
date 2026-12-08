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

    nixosModules.impermanence = { config, lib, ... }: {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      services.openssh.hostKeys = [
        {
          path = "/etc/ssh/ssh_host_ed25519_key";
          type = "ed25519";
        }
      ];

      preservation.preserveAt."/persist".files = lib.concatMap (key: [
        {
          file = key.path;
          how = "symlink";
          configureParent = true;
        }
        {
          file = "${key.path}.pub";
          how = "symlink";
        }
      ]) config.services.openssh.hostKeys;
    };
  };
}
