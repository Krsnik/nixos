{...}: {
  dyn-gandi = {
    enable = true;
    timer = 300;

    settings = {
      api = {
        "/home/kristian/.keys/gandi" = {
          "krsnik.at" = ["@" "vpn" "git" "cloud" "theater" "plex" "neko" "manga" "manga.nadja"];
        };
      };
      resolvers = [
        "https://ifconfig.me/ip"
        "https://me.gandi.net"
      ];
      ttl = 300;
      log_path = "/home/kristian/dyn-gandi.log";
    };
  };
}
