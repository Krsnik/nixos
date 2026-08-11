args@{ inputs, self, ... }:
{
  flake = {
    nixosModules.cloudns = { config, ... }: {
      imports = [
        inputs.cloudns.nixosModules.default
        args.config.flake.nixosModules.homebase-secrets
      ];

      cloudns = {
        enable = true;
        timer = 300;

        settings = {
          api = {
            "${config.sops.secrets.cloudflare-api-key.path}" = {
              "krsnik.at" = [
                "@"
                "vpn"
                "ci"
                "git"
                "theater"
                "plex"
                "neko"
                "manga"
                "manga.nadja"
                "anki"
                "track"
                "share"
              ];
            };
          };
          resolvers = [
            "https://ifconfig.me/ip"
            "https://me.gandi.net"
          ];
          log-path = "/var/log/cloudns/log.jsonl";
        };
      };
    };

    nixosModules.homebase-secrets = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      sops = {
        useSystemdActivation = true;
        secrets.cloudflare-api-key = {
          sopsFile = "${self}/secrets/homebase.sops.yaml";
          owner = config.cloudns.user;
        };
      };
    };

    nixosModules.blocky = { config, lib, ... }: {
      # Add the resolvers to all allowlists so that they are not blocked by Blocky.
      services.blocky.settings.blocking.allowlists = lib.mkAfter (
        lib.mapAttrs (
          name: value:
          builtins.map (resolver: ''
            ${self.lib.getFqdn resolver}
          '') config.cloudns.settings.resolvers
        ) config.services.blocky.settings.blocking.denylists
      );
    };
  };
}
