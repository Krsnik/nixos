{
  flake = {
    nixosModules.radicale =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        mailAccounts = config.mailserver.accounts;
        htpasswd = pkgs.writeText "radicale.users" (
          lib.concatStrings (
            lib.flip lib.mapAttrsToList mailAccounts (mail: user: mail + ":" + user.hashedPassword + "\n")
            ++ [ "gabriele@krsnik.at:$2b$05$b25WAQMuaF1NDgTFLl9f4uEuCofSQq1Yih5YY8GmbgqG5zGSZup0G\n" ]
          )
        );
      in
      {
        services = {
          radicale = {
            enable = true;

            settings = {
              auth = {
                type = "htpasswd";
                htpasswd_filename = "${htpasswd}";
                htpasswd_encryption = "bcrypt";
              };
            };
          };

          nginx = {
            enable = true;

            virtualHosts = {
              "cal.krsnik.at" = {
                forceSSL = true;
                enableACME = true;

                locations."/" = {
                  proxyPass = "http://localhost:5232/";
                  extraConfig = ''
                    proxy_set_header  X-Script-Name "";
                    proxy_set_header  X-Forwarded-For $proxy_add_x_forwarded_for;
                    proxy_pass_header Authorization;
                  '';
                };
              };
            };
          };
        };

        networking.firewall.allowedTCPPorts = builtins.map (
          x: x.port
        ) config.services.nginx.virtualHosts."cal.krsnik.at".listen;
      };
  };
}
