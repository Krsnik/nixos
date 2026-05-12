{ ... }:
{
  cloudns = {
    enable = true;
    timer = 300;

    settings = {
      api = {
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
}
