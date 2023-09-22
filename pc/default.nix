{config, ...}: {
  imports = [
    ./hardware-configuration.nix
  ];

  config = {
    boot = {
      initrd = {
        # Setup keyfile
        secrets."/crypto_keyfile.bin" = null;

        # Enable swap on luks
        luks.devices."luks-3c01f0b7-cc86-4fb5-9ccc-4f9d398c9c16" = {
          device = "/dev/disk/by-uuid/3c01f0b7-cc86-4fb5-9ccc-4f9d398c9c16";
          keyFile = "/crypto_keyfile.bin";
        };
      };
    };

    # Most wayland compositors need this
    hardware.nvidia = {
      modesetting.enable = true;

      # Fix graphical corruption on suspend/resume
      # https://nixos.wiki/wiki/Nvidia#Fix_graphical_corruption_on_suspend.2Fresume
      powerManagement.enable = true;
      package = config.boot.kernelPackages.nvidiaPackages.stable;
    };

    services.xserver.videoDrivers = ["nvidia"];

    programs.bash.shellAliases = {
      nrs = "sudo nixos-rebuild switch --flake /etc/nixos#pc";
      nrb = "sudo nixos-rebuild boot --flake /etc/nixos#pc";
    };

    services.syncthing = {
      devices.Laptop = {id = "NRLJNJD-CLG6VKD-QO3QLIN-LCAL6GK-WKAQW6S-JBPYUD3-IGFCQ7O-BHEKIQL";};
      folders.Sync.devices = ["Laptop"];
    };
  };
}
