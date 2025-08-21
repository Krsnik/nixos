{
  config,
  pkgs,
  lib,
  ...
}:
let
  inherit (lib) concatStrings mapAttrsToList flip;
in
let
  mailAccounts = config.mailserver.loginAccounts;
  htpasswd = pkgs.writeText "radicale.users" (
    concatStrings (
      flip mapAttrsToList mailAccounts (mail: user: mail + ":" + user.hashedPassword + "\n")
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

  networking.firewall.allowedTCPPorts = [
    80
    443
  ];
}
