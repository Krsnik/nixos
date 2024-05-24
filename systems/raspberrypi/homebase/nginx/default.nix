{pkgs, ...}: {
  networking.firewall.allowedTCPPorts = [
    80 # HTTP
    443 # HTTPS
  ];
  networking.firewall.allowedUDPPorts = [
    80 # HTTP
    443 # HTTPS
  ];

  # For neko
  networking.firewall.allowedUDPPortRanges = [
    {
      from = 52000;
      to = 52100;
    }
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
      server = "10.0.0.101";
      neko = "10.0.0.102";
      listen = [
        {
          addr = "0.0.0.0";
          port = 80;
        }
        {
          addr = "0.0.0.0";
          port = 443;
          ssl = true;
        }
      ];
      ssl = {
        forceSSL = true;
        enableACME = true;
      };
    in {
      "cloud.krsnik.at" = import ./cloud.krsnik.at.nix {
        inherit server listen ssl;
        port = 9001;
      };
      "theater.krsnik.at" = import ./theater.krsnik.at.nix {
        inherit server listen ssl;
        port = 8096;
      };
      "git.krsnik.at" = import ./git.krsnik.at.nix {
        inherit server listen ssl;
        port = 13000;
      };
      "plex.krsnik.at" = import ./plex.krsnik.at.nix {
        inherit server listen ssl;
        port = 32400;
      };
      "neko.krsnik.at" = import ./neko.krsnik.at.nix {
        inherit listen ssl;
        server = neko;
        port = 8080;
      };
      "manga.krsnik.at" = import ./manga.krsnik.at.nix {
        inherit server listen ssl;
        port = 9456;
      };
      "manga.nadja.krsnik.at" = import ./manga.nadja.krsnik.at.nix {
        inherit server listen ssl;
        port = 9457;
      };
    };
  };
}
