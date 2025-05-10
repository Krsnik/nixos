{ ... }:
{
  cloudns = {
    enable = true;
    timer = 300;

    settings = {
      api = {
        "/run/keys/cloudflare" = {
          "krsnik.at" = [ "offsite" ];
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
