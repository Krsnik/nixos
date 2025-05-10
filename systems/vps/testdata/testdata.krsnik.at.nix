{ pkgs, ... }:
rec {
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

  services.testdata = {
    enable = true;

    host = "0.0.0.0";
    port = 9250;

    settings = {
      keys = [ "5af8349496406b0f7e1419c9205221cf" ];
      max-size = "2GB";
      max-data = "1TB";
      buffer-size = "12MiB";
      database = "/home/kristian/testdata/database.json";
      database-update-interval = 5.0;
      log = "/home/kristian/testdata/log.jsonl";
    };
  };

  services.nginx = {
    enable = true;

    package = pkgs.nginxStable.override { openssl = pkgs.libressl; };
    virtualHosts =
      let
        server = "127.0.0.1";
        port = services.testdata.port;

        proxy = {
          locations."/" = {
            proxyPass = "http://${server}:${toString port}/";
            recommendedProxySettings = true;
          };
          extraConfig = ''
            client_max_body_size 0M;
          '';
          enableACME = true;
          addSSL = true;
        };
      in
      {
        "testdata.krsnik.at" = proxy;
        "ipv4.testdata.krsnik.at" = proxy;
        "ipv6.testdata.krsnik.at" = proxy;
      };
  };
}
