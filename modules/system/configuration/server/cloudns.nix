{ inputs, ... }: {
  flake = {
    nixosModules.cloudns = { config, ... }: {
      imports = [
        inputs.cloudns.nixosModules.default
      ];

      cloudns = {
        enable = true;
        timer = 300;

        settings = {
          api = {
            # TODO: use sops
            "/home/kristian/.keys/cloudflare" = {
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
