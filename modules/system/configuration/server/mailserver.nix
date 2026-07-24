{ inputs, ... }: {
  flake = {
    nixosModules.mailserver = { config, ... }: {
      imports = [
        inputs.mailserver.nixosModule
      ];

      mailserver = {
        enable = true;

        stateVersion = 5;

        systemDomain = "krsnik.at";
        fqdn = "mail.krsnik.at";

        domains = [
          "krsnik.at"
          "krezzlu.com"
        ];

        # Reference the existing ACME configuration created by nginx
        x509.useACMEHost = config.mailserver.fqdn;

        srs = {
          enable = true;
          domain = "srs.mail.krsnik.at";
        };

        dmarcReporting.enable = true;

        # A list of all accounts. To create the password hashes, use:
        # nix shell nixpkgs#mkpasswd -c mkpasswd -m bcrypt
        accounts = {
          "kristian@krsnik.at" = {
            hashedPassword = "$2b$05$K/eaI84zD/.kZHQ/jt/vdeboVMWw0zjQGn0wjOeWuiufzXKOdIKRa";

            aliases = [
              "postmaster@krsnik.at"
              "abuse@krsnik.at"
              "gabriele@krsnik.at"
              "@krsnik.at"

              "postmaster@krezzlu.com"
              "abuse@krezzlu.com"
              "@krezzlu.com"
            ];
          };

          "truenas@krsnik.at" = {
            hashedPassword = "$2b$05$/CZFT2p6bPQOkPVMKZvHXeMDZUtABlV0Edq0YG4zXKyvvhMxGiMnK";
          };

          "delta.kristian@krsnik.at" = {
            hashedPassword = "$2b$05$Mo/jy8I0orHwWIlrg1AfC.kEWkaCRK/GtgyOjo9WsVa0UJZFpTlvW";
          };

          "forgejo@krsnik.at" = {
            hashedPassword = "$2b$05$0oiFP7xv/UXygu874k3z4eDuuQmRVQ0c4IRH/8DCseDvW5E1tpW7W";
          };

          "fritzbox@krsnik.at" = {
            hashedPassword = "$2b$05$Eg9M47A1hQlwI/dJE5cU6.wRyV6JbfZcNngy3rRlvwKTAmBe9JsZu";
          };

          "dmarc@krsnik.at" = {
            hashedPassword = "$2b$05$Ozn6K0tW4tzhJLr0F5w4ee7bY792JCPvuxL84Dul5rP1hrP8MZc7C";
          };

          "share@krsnik.at" = {
            hashedPassword = "$2b$05$6PDjYuggMZP4WF9tczJMA.GjKQeUmYZu9H3/EkCw1zhj6DteEhQk.";
          };
        };

        forwards = {
          "truenas@krsnik.at" = "kristian@krsnik.at";
          "forgejo@krsnik.at" = "kristian@krsnik.at";
          "fritzbox@krsnik.at" = "kristian@krsnik.at";
          "dmarc@krezzlu.com" = "dmarc@krsnik.at";
        };

        enableManageSieve = true;
      };

      # Enable ACME HTTP-01 challenge with nginx
      services.nginx = {
        enable = true;
        virtualHosts.${config.mailserver.fqdn}.enableACME = true;
      };

      security.acme = {
        acceptTerms = true;
        defaults.email = "red.acme@krsnik.at";
      };

      networking.firewall.allowedTCPPorts = builtins.map (
        x: x.port
      ) config.services.nginx.virtualHosts."${config.mailserver.fqdn}".listen;
    };
  };
}
