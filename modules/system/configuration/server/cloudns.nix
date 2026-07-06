{
  flake = {
    nixosModules.outage-detector = { config, ... }: {
      cloudns = {
        enable = true;
        timer = 300;

        settings = {
          api = {
            "${config.sops.secrets.cloudflare.path}" = {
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
          log-path = "/home/kristian/cloudns.jsonl";
        };
      };
    };
  };
}
