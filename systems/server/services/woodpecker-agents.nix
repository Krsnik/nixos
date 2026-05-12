{ ... }:
let
  woodpeckerServerHost = "10.0.0.113";
  woodpeckerServerGrpcPort = 9000;
  agentSecret = "de58a7d465059a1007789c566d42a9c677cb424603ad858bc926bc4252d097ec";
in
{
  virtualisation.docker.enable = true;

  users = {
    users."woodpecker-agent-docker" = {
      uid = 568;
      group = "woodpecker-agent-docker";
      isSystemUser = true;
    };
    groups."woodpecker-agent-docker" = {
      gid = 568;
    };
  };

  services.woodpecker-agents.agents = {
    docker = {
      enable = true;

      environment = {
        WOODPECKER_SERVER = "${woodpeckerServerHost}:${toString woodpeckerServerGrpcPort}";
        WOODPECKER_AGENT_SECRET = agentSecret;
      };

      extraGroups = [ "docker" ];
    };

  };
}
