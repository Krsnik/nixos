{ self, ... }: {
  flake = {
    # Set by a service on the host where it runs; the reverse proxy collects them from all hosts.
    # Removing the service (its one import) removes its vhost, LAN name and public DNS record with it.
    nixosModules.reverse-proxy-vhosts = { lib, ... }: {
      key = "reverse-proxy-vhosts";

      options.reverse-proxy.virtualHosts = lib.mkOption {
        type = with lib.types; attrsOf deferredModule;
        default = { };
        example."git.example.com" = {
          public = true;
          locations."/".proxyPass = "http://10.0.0.7:3000";
        };
        description = "nginx virtual hosts (`services.nginx.virtualHosts` syntax plus `public`) for the reverse proxy.";
      };
    };

    # The front door for every service under its domains. Services declare their nginx vhost by full name
    # (reverse-proxy.virtualHosts on any host, or services.nginx.virtualHosts here) and whether it is `public`;
    # everything else is derived from the longest configured domain the name falls under:
    # - every vhost gets https (forceSSL) from that domain's wildcard cert and a LAN DNS record (blocky);
    # - public vhosts also get a public DNS record (a dynamic A record with this host's current public IP);
    # - local vhosts only allow the private subnets.
    #
    # The cert has to be DNS-01: wildcards require it, and local names have no public record anyway.
    nixosModules.reverse-proxy =
      { config, lib, ... }:
      let
        cfg = config.reverse-proxy;
        vhosts = config.services.nginx.virtualHosts;

        # The longest configured domain a name falls under, or null.
        domainOf =
          name:
          lib.findFirst (domain: name == domain || lib.hasSuffix ".${domain}" name) null (
            lib.sort (a: b: lib.stringLength a > lib.stringLength b) cfg.domains
          );
        # The name within its domain, "@" for the domain itself.
        nameIn = domain: name: if name == domain then "@" else lib.removeSuffix ".${domain}" name;

        # Every named vhost; the catch-all (`default`) has no name to match.
        vhostNames = lib.filter (name: !vhosts.${name}.default) (lib.attrNames vhosts);
        unmatched = lib.filter (name: domainOf name == null) vhostNames;
        namesIn = domain: lib.filter (name: domainOf name == domain) vhostNames;
      in
      {
        imports = [
          self.nixosModules.impermanent-root
          self.nixosModules.dns-zones
          self.nixosModules.reverse-proxy-vhosts
          {
            # The vhosts services declare on their own hosts, merged as if written here.
            services.nginx.virtualHosts = lib.mkMerge (
              map (
                host:
                # A function: the vhost type takes plain attrsets as config only, without imports.
                lib.mapAttrs (_: vhost: _: { imports = [ vhost ]; }) host.config.reverse-proxy.virtualHosts or { }
              ) (lib.attrValues self.nixosConfigurations)
            );
          }
          {
            options.services.nginx.virtualHosts = lib.mkOption {
              type = lib.types.attrsOf (
                lib.types.submodule (
                  { name, config, ... }: {
                    options.public = lib.mkEnableOption "access from outside the private subnets";

                    options.lanRecord = lib.mkOption {
                      type = lib.types.bool;
                      default = true;
                      description = ''
                        Whether blocky answers this name with the LAN address. Off for names that must resolve to
                        the public record even inside, e.g. the tailnet's coordination server: tailnet clients look
                        names up through blocky, but tailscaled reaches the server outside the tunnel.
                      '';
                    };

                    options.topologyService = lib.mkOption {
                      type = lib.types.str;
                      # The name within its domain, dots as dashes (manga.nadja -> manga-nadja).
                      default = lib.replaceStrings [ "." ] [ "-" ] (
                        if domainOf name == null || domainOf name == name then name else nameIn (domainOf name) name
                      );
                      defaultText = "the name within its domain, dots as dashes";
                      description = ''
                        The nix-topology service this vhost belongs to, on the node it proxies to; set it where
                        nix-topology names the service differently (e.g. `jellyfin` for theater.example.com).
                      '';
                    };

                    config = {
                      # The other SSL modes are mutually exclusive with forceSSL, so leave vhosts that set them alone.
                      forceSSL = lib.mkDefault (!config.onlySSL && !config.addSSL && !config.rejectSSL);

                      # Reported here, not only by the assertion: nginx fails on the missing certificate before that.
                      useACMEHost =
                        lib.mkIf ((config.forceSSL || config.onlySSL || config.addSSL) && !config.enableACME)
                          (
                            lib.mkDefault (
                              if domainOf name == null then
                                throw "reverse-proxy: vhost ${name} is under none of the domains ${lib.concatStringsSep ", " cfg.domains}."
                              else
                                domainOf name
                            )
                          );

                      # First, whatever order the vhost's own extraConfig was declared in.
                      extraConfig = lib.mkIf (!config.public) (
                        lib.mkBefore ''
                          ${lib.concatMapStrings (subnet: ''
                            allow ${subnet};
                          '') cfg.privateSubnets}
                          deny all;
                        ''
                      );
                    };
                  }
                )
              );
            };
          }
        ];

        options.reverse-proxy = {
          domains = lib.mkOption {
            type = with lib.types; nonEmptyListOf str;
            example = [
              "example.com"
              "example.org"
            ];
            description = ''
              The domains (DNS zones) the vhosts are named under; each gets a wildcard certificate. A vhost belongs to
              the longest one its name falls under, and one under none is an error.
            '';
          };

          address = lib.mkOption {
            type = lib.types.str;
            description = "This host's LAN address, which the vhost names resolve to in blocky.";
          };

          privateSubnets = lib.mkOption {
            type = with lib.types; listOf str;
            example = [ "10.0.0.0/8" ];
            description = "Subnets allowed to reach vhosts that aren't `public`.";
          };

          acmeEmail = lib.mkOption {
            type = lib.types.str;
            default = "acme@${lib.head cfg.domains}";
            defaultText = lib.literalExpression ''"acme@''${lib.head config.reverse-proxy.domains}"'';
            description = "Contact address for the ACME account.";
          };

          cloudflareTokenFile = lib.mkOption {
            type = lib.types.str;
            description = "Cloudflare API token with DNS edit permission for the domains (DNS-01 validation).";
          };
        };

        config = {
          # The wildcard certificate: reissuable, but within Let's Encrypt's rate limits.
          impermanent-root.directories = [
            {
              directory = "/var/lib/acme";
              user = "acme";
              group = "acme";
              mode = "0755";
            }
          ];

          assertions = [
            {
              assertion = unmatched == [ ];
              message = "reverse-proxy: vhosts ${lib.concatStringsSep ", " unmatched} are under none of the domains ${lib.concatStringsSep ", " cfg.domains}.";
            }
          ];

          networking.firewall.allowedTCPPorts = [
            80
            443
          ];

          # IPv4 only: blocky answers no AAAA for these names and the dynamic record is A only.
          services.nginx = {
            enable = true;
            defaultListenAddresses = [ "0.0.0.0" ];
          };

          # Not for a domain itself: blocky would answer all its subdomains too, and their other record types empty.
          # Those go through the public record (the router forwards the public IP back into the LAN).
          services.blocky.settings.customDNS.mapping = lib.genAttrs (lib.filter (
            name: domainOf name != name && vhosts.${name}.lanRecord
          ) vhostNames) (_: cfg.address);

          # This host's public IP is dynamic: every public vhost gets an A record with the current IP.
          dns.zones = lib.genAttrs cfg.domains (
            domain:
            lib.genAttrs (map (nameIn domain) (lib.filter (name: vhosts.${name}.public) (namesIn domain))) (_: {
              A.values = [ { dynamic = true; } ];
            })
          );

          security.acme = {
            acceptTerms = true;
            defaults.email = cfg.acmeEmail;

            certs = lib.genAttrs cfg.domains (domain: {
              domain = "*.${domain}";
              # *.<domain> covers neither the domain itself nor more than one level, so add the domain if a vhost
              # uses it and a wildcard for every deeper parent domain.
              extraDomainNames =
                lib.optional (lib.elem domain (namesIn domain)) domain
                ++ lib.unique (
                  map (name: "*.${lib.concatStringsSep "." (lib.drop 1 (lib.splitString "." name))}") (
                    lib.filter (name: name != domain && lib.length (lib.splitString "." (nameIn domain name)) > 1) (
                      namesIn domain
                    )
                  )
                );
              dnsProvider = "cloudflare";
              credentialFiles.CF_DNS_API_TOKEN_FILE = cfg.cloudflareTokenFile;
              group = config.services.nginx.group;
            });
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
  };
}
