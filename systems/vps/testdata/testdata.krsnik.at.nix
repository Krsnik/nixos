{pkgs, ...}: {
  networking.firewall.allowedTCPPorts = [
    80 # HTTP
    443 # HTTPS
  ];
  networking.firewall.allowedUDPPorts = [
    80 # HTTP
    443 # HTTPS
  ];

  # For SSL
  security.acme = {
    acceptTerms = true;
    defaults.email = "red.acme@krsnik.at";
  };

  services.nginx = {
    enable = true;
    package = pkgs.nginxStable.override {openssl = pkgs.libressl;};
    virtualHosts = let
      server = "127.0.0.1";
      port = 9250;

      proxy = {
        locations."/" = {
          proxyPass = "http://${server}:${toString port}/";
          extraConfig = ''
            proxy_set_header Host $host;
          '';
        };
        extraConfig = ''
          client_max_body_size 0M;
        '';
        enableACME = true;
        addSSL = true;
      };
    in {
      "testdata.krsnik.at" = proxy;
      "ipv4.testdata.krsnik.at" = proxy;
      "ipv6.testdata.krsnik.at" = proxy;
    };
  };
}
