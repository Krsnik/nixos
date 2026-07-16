{ inputs, ... }: {
  flake = {
    nixosModules.ssh-server = { config, ... }: {
      services.openssh = {
        enable = true;
        openFirewall = true;
        settings = {
          PasswordAuthentication = false; # require public key authentication for better security
          PermitRootLogin = "no";
        };
      };

      services.fail2ban = {
        enable = config.services.openssh.enable;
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
