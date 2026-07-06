{
  flake = {
    nixosModules.server-ssh = { config, lib, ... }: {
      services.openssh = {
        enable = true;
        settings.PasswordAuthentication = false; # require public key authentication for better security
        settings.PermitRootLogin = lib.mkForce "no";
      };

      services.fail2ban = {
        enable = config.services.openssh.enable;
      };

      # Open ports for SSH
      networking.firewall = {
        allowedTCPPorts = config.services.openssh.ports;
      };
    };
  };
}
