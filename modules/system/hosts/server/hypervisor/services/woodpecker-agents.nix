{ inputs, self, ... }:
let
  grpc_port = 9000;
in
{
  flake = {
    nixosModules.service-woodpecker-agents = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
      ];

      sops = {
        useSystemdActivation = true;

        defaultSopsFile = self.lib.rootPath "secrets/woodpecker-agents.sops.yaml";
        secrets = {
          "agents/container/agent-secret" = { };
        };

        templates.woodpecker-agents-container = {
          content = ''
            WOODPECKER_AGENT_SECRET=${config.sops.placeholder."agents/container/agent-secret"}
          '';
        };
      };

      virtualisation.podman = {
        enable = true;
      };

      services.woodpecker-agents.agents = {
        container = {
          enable = true;

          extraGroups = [ "podman" ];

          environment = {
            WOODPECKER_SERVER = "${self.inventory.woodpecker-server.ip}:${toString grpc_port}";
            WOODPECKER_BACKEND = "docker";
            WOODPECKER_MAX_WORKFLOWS = "5";
            DOCKER_HOST = "unix:///run/podman/podman.sock";
          };

          environmentFile = [
            config.sops.templates.woodpecker-agents-container.path
          ];
        };
      };
    };

    nixosModules.woodpecker-agents = {
      imports = [
        self.nixosModules.microvm-services
      ];

      microvm-services = {
        woodpecker-agents = {
          memorySize = 2560;
          mac = "02:00:00:00:00:07";
          nicLink = "ens2";
          nicId = "nic-wp-agents";
          modules = [
            self.nixosModules.remote-deploy
            self.nixosModules.topology
            self.nixosModules.service-woodpecker-agents
          ];
          volumes = {
            tmp-var = {
              mountPoint = "/var";
              size = 20 * 1024;
            };
          };
        };
      };
    };
  };
}
