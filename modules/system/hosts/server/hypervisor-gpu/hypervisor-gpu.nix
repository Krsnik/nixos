{ inputs, self, ... }:
{
  flake = {
    nixosModules.hypervisor-gpu = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.nvme-of
      ];

      networking.hostName = "hypervisor-gpu";

      sops.useSystemdActivation = true;

      sops.secrets = {
        # Reconnect when a value changes; sops-nix compares the decrypted values, so other edits to the file don't.
        "nvmeofKey" = {
          sopsFile = self.lib.rootPath "secrets/hypervisor-gpu.sops.yaml";
          restartUnits = config.nvme-of.connectUnits;
        };
        "nvmeofCtrlKey" = {
          sopsFile = self.lib.rootPath "secrets/hypervisor-gpu.sops.yaml";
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
