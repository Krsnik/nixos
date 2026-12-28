{ self, ... }: {
  flake = {
    nixosModules.woodpecker-agents = self.lib.sandbox "woodpecker-agents" ({
      topology.name = "Woodpecker Agents";

      vm = {
        # A container pipeline takes about 1–2 CPUs. Together with attic's 2, this fills the hypervisor's 6 cores
        # when both are busy; the other VMs share what is left.
        vcpu = 4;
        memorySize = 2560;
        memoryPriority = "low";
        nicId = "nic-wp-agents";
        volumes.tmp-var = {
          mountPoint = "/var";
          size = 20 * 1024;
        };
      };

      secrets.entries."agents/container/agent-secret" = { };

      nixos = { config, ... }: {

        sops = {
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
              # GRPC_ADDR is ":<port>".
              WOODPECKER_SERVER = "${self.inventory.woodpecker-server.ip}${(self.lib.configOf "woodpecker-server").services.woodpecker-server.environment.GRPC_ADDR}";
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
    });
  };
}
