{...}: {
  dyn-gandi = {
    enable = true;
    timer = 300;

    settings = {
      api = {
        "/run/keys/gandi" = {
          "krsnik.at" = ["offsite"];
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
