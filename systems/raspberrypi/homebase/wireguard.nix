{pkgs, ...}: {
  networking.firewall.allowedUDPPorts = [51820];

  networking.nat.enable = true;
  networking.nat.externalInterface = "enu1u1u1";
  networking.nat.internalInterfaces = ["wg0"];

  networking.wireguard.interfaces.wg0 = {
    # Determines the IP address and subnet of the server's end of the tunnel interface.
    ips = ["10.100.0.1/24"];

    # The port that WireGuard listens to. Must be accessible by the client.
    listenPort = 51820;

    # This allows the wireguard server to route your traffic to the internet and hence be like a VPN
    # For this to work you have to set the dnsserver IP of your router (or dnsserver of choice) in your clients
    postSetup = ''
      ${pkgs.iptables}/bin/iptables -t nat -A POSTROUTING -s 10.100.0.0/24 -o eth0 -j MASQUERADE
    '';

    # This undoes the above command
    postShutdown = ''
      ${pkgs.iptables}/bin/iptables -t nat -D POSTROUTING -s 10.100.0.0/24 -o eth0 -j MASQUERADE
    '';

    # Path to the private key file.
    #
    # Note: The private key can also be included inline via the privateKey option,
    # but this makes the private key world-readable; thus, using privateKeyFile is
    # recommended.
    privateKeyFile = "/run/keys/wireguard";

    peers = [
      # List of allowed peers.
      {
        # Phone
        publicKey = "5Z7y2LU04gXKI92Io8k1sbjP3argcskQvdllR/ogoi8=";
        allowedIPs = ["10.100.0.2/32"];
      }
      {
        # Laptop
        publicKey = "fQLO13MKeFzdRamzoJfRZx1Dc6FYqhHaQlzGG6o93mU=";
        allowedIPs = ["10.100.0.3/32"];
      }
    ];
  };
}
