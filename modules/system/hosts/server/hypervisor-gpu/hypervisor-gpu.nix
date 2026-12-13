{ inputs, self, ... }:
{
  flake = {
    nixosModules.hypervisor-gpu = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.nvme-of
        self.nixosModules.monitored
      ];

      # Utilisation, memory, temperature and the encoder sessions of the GPU Jellyfin transcodes on.
      services.prometheus.exporters.nvidia-gpu.enable = true;
      monitoring = {
        scrape.nvidia-gpu.port = config.services.prometheus.exporters.nvidia-gpu.port;
        dashboards.nvidia-gpu = {
          id = 14574;
          revision = 21;
          hash = "sha256-tkb8WjvzaDGDBs/Hs8VXztciuhqutxFr4QpvLlha/+U=";
        };
      };

      sops.useSystemdActivation = true;

      sops.secrets = {
        # Reconnect when a value changes; sops-nix compares the decrypted values, so other edits to the file don't.
        "nvmeofKey" = {
          sopsFile = self.lib.rootPath "secrets/hosts/hypervisor-gpu.sops.yaml";
          restartUnits = config.nvme-of.connectUnits;
        };
        "nvmeofCtrlKey" = {
          sopsFile = self.lib.rootPath "secrets/hosts/hypervisor-gpu.sops.yaml";
          restartUnits = config.nvme-of.connectUnits;
        };
      };

      nvme-of = {
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:fbfd481d-3f94-49a8-ae86-5ffd7fe62572";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
      };

      swapDevices = [
        {
          device = "/var/lib/swapfile";
          size = 8 * 1024;
        }
      ];
    };
  };
}
