{lib, ...}: {
  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false; # require public key authentication for better security
    settings.PermitRootLogin = lib.mkForce "no";
  };

  # Open ports for SSH
  networking.firewall = {
    allowedTCPPorts = [22];
    allowedUDPPorts = [22];
  };
}
