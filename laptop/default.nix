{...}: {
  imports = [
    ./hardware-configuration.nix
    ./wireguard.nix
  ];

  config = {
    # Setup keyfile
    boot.initrd.secrets = {
      "/crypto_keyfile.bin" = null;
    };

    # Enable swap on luks
    boot.initrd.luks.devices."luks-e4efd4d2-0614-414c-92f5-c7f42ee1e600" = {
      device = "/dev/disk/by-uuid/e4efd4d2-0614-414c-92f5-c7f42ee1e600";
      keyFile = "/crypto_keyfile.bin";
    };

    services.fprintd.enable = true; # use `fprintd-enroll` to add a fingerprint
    services.auto-cpufreq.enable = true;

    programs.bash.shellAliases = {
      nrs = "sudo nixos-rebuild switch --flake /etc/nixos#laptop";
      nrb = "sudo nixos-rebuild boot --flake /etc/nixos#laptop";
    };

    services.syncthing = {
      devices.PC = {id = "3ZD7SFN-GAINOPT-26X2EVU-HYDPYOA-CCZLT26-Z6GVXQU-3KQLR36-VWAJEAT";};
      folders.Sync.devices = ["PC"];
    };
  };
}
