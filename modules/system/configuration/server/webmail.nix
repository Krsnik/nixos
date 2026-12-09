{
  flake = {
    nixosModules.webmail = { config, ... }: {
      topology.self.services.roundcube = {
        name = "Roundcube";
        info = "Webmail";
      };

      services.roundcube = {
        enable = true;
        # this is the url of the vhost, not necessarily the same as the fqdn of
        # the mailserver
        hostName = config.mailserver.fqdn;
        extraConfig = ''
          $config['imap_host'] = "ssl://${config.mailserver.fqdn}";
          $config['smtp_host'] = "ssl://${config.mailserver.fqdn}";
          $config['smtp_user'] = "%u";
          $config['smtp_pass'] = "%p";
          $config['plugins'] = [
            ${if config.mailserver.listeners.manageSieve.enable then "'managesieve'" else ""}
          ];
        '';
      };

      services.nginx.enable = true;

      networking.firewall.allowedTCPPorts = [
        80
        443
      ];
    };
  };
}
