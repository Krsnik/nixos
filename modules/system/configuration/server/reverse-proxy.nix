{ inputs, self, ... }:
let
  domain = "krsnik.at";
in
{
  flake = {
    # The front door for every krsnik.at service on this host. A service module only declares its nginx vhost
    # and whether it is `public`; everything else is derived here:
    # - every vhost gets https (forceSSL) from one wildcard cert and a LAN DNS record (blocky);
    # - public vhosts also get a public DNS record (a dynamic A record with this host's current public IP);
    # - local vhosts only allow private subnets.
    #
    # The cert has to be DNS-01: wildcards require it, and local names have no public record anyway.
    nixosModules.reverse-proxy =
      { config, lib, ... }:
      let
        vhostNames = lib.filter (lib.hasSuffix ".${domain}") (
          builtins.attrNames config.services.nginx.virtualHosts
        );
        publicNames = lib.filter (name: config.services.nginx.virtualHosts.${name}.public) vhostNames;
      in
      {
        imports = [
          inputs.sops-nix.nixosModules.sops
          self.nixosModules.dns-zones
          {
            options.services.nginx.virtualHosts = lib.mkOption {
              type = lib.types.attrsOf (
                lib.types.submodule (
                  { config, ... }: {
                    options.public = lib.mkEnableOption "access from outside the private subnets";

                    config = {
                      # The other SSL modes are mutually exclusive with forceSSL, so leave vhosts that set them alone.
                      forceSSL = lib.mkDefault (!config.onlySSL && !config.addSSL && !config.rejectSSL);

                      useACMEHost = lib.mkIf (
                        (config.forceSSL || config.onlySSL || config.addSSL) && !config.enableACME
                      ) (lib.mkDefault domain);

                      extraConfig = lib.mkIf (!config.public) ''
                        ${lib.concatMapStrings (subnet: ''
                          allow ${subnet};
                        '') self.inventory.privateSubnets}
                        deny all;
                      '';
                    };
                  }
                )
              );
            };
          }
        ];

        sops = {
          useSystemdActivation = true;
          secrets.cloudflare-api-key.sopsFile = self.lib.rootPath "secrets/homebase.sops.yaml";
        };

        networking.firewall.allowedTCPPorts = [
          80
          443
        ];

        # IPv4 only: blocky answers no AAAA for these names and the dynamic record is A only.
        services.nginx = {
          enable = true;
          defaultListenAddresses = [ "0.0.0.0" ];
        };

        services.blocky.settings.customDNS.mapping = lib.genAttrs vhostNames (
          _: self.inventory.homebase.ip
        );

        # This host's public IP is dynamic: every public vhost gets an A record with the current IP.
        dns.zones.${domain} = lib.genAttrs (map (lib.removeSuffix ".${domain}") publicNames) (_: {
          A.values = [ { dynamic = true; } ];
        });

        security.acme = {
          acceptTerms = true;
          defaults.email = "acme@${domain}";

          certs.${domain} = {
            domain = "*.${domain}";
            # *.krsnik.at only covers one level, so add a wildcard for every deeper parent domain.
            extraDomainNames = lib.unique (
              map (name: "*.${lib.concatStringsSep "." (lib.drop 1 (lib.splitString "." name))}") (
                lib.filter (
                  name: lib.length (lib.splitString "." (lib.removeSuffix ".${domain}" name)) > 1
                ) vhostNames
              )
            );
            dnsProvider = "cloudflare";
            credentialFiles.CF_DNS_API_TOKEN_FILE = config.sops.secrets.cloudflare-api-key.path;
            group = config.services.nginx.group;
          };
        };

        # Names without a vhost of their own (typos, stale DNS, scanners) would otherwise get whichever vhost nginx
        # picks first. Refuse the TLS handshake on 443 and close the connection on 80 instead.
        services.nginx.virtualHosts."unknown-host" = {
          default = true;
          rejectSSL = true;
          locations."/".return = "444";
        };
      };
  };
}
