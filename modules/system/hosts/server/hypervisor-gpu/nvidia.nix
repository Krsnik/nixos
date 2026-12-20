{ self, ... }: {
  flake = {
    nixosModules.hypervisor-gpu-nvidia = {
      # The GPU (passed through by TrueNAS) and its driver; facter only detects it.
      # Imported by every GPU service too; the key makes the module system load it once.
      key = "hypervisor-gpu-nvidia";

      imports = [
        self.nixosModules.unfree
      ];

      allowedUnfreePackageNames = [
        "nvidia-x11"
        "nvidia-settings"
        "nvidia-kernel-modules"
      ];

      hardware.graphics.enable = true;
      hardware.nvidia-container-toolkit.enable = true;
      services.xserver.videoDrivers = [ "nvidia" ];

      hardware.nvidia = {
        open = false;
        branch = "legacy_580";
        modesetting.enable = true;
      };
    };
  };
}
