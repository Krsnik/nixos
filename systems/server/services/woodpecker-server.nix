{ ... }:
let
  host = "https://ci.krsnik.at";
  port = 8000;
  grpcPort = 9000;
  agentSecret = "de58a7d465059a1007789c566d42a9c677cb424603ad858bc926bc4252d097ec";

in
{
  networking.firewall.allowedTCPPorts = [
    port
    grpcPort
  ];

  users = {
    users."woodpecker-server" = {
      uid = 568;
      group = "woodpecker-server";
      isSystemUser = true;
    };
    groups."woodpecker-server" = {
      gid = 568;
    };
  };

  services.woodpecker-server = {
    enable = true;

    environment = {
      WOODPECKER_OPEN = "false";
      WOODPECKER_ADMIN = "kristian";
      WOODPECKER_HOST = host;
      WOODPECKER_GRPC_ADDR = ":${toString grpcPort}";
      # Generate with: openssl rand -hex 32
      WOODPECKER_AGENT_SECRET = agentSecret;
      WOODPECKER_FORGEJO = "true";
      WOODPECKER_FORGEJO_URL = "https://git.krsnik.at";
      WOODPECKER_FORGEJO_CLIENT = "0c3c8fb2-d5d6-434d-ba54-f5e51a78ba30";
      WOODPECKER_FORGEJO_SECRET = "gto_hgtl2pkoh2vadoo6fpxzftsoy6gorqb4pqtrzki5tcszsxqttcna";
    };
  };
}
