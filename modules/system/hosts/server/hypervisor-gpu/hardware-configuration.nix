{ self, ... }: {
  flake = {
    nixosModules.hypervisor-gpu-hardware-configuration = {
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
