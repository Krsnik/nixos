{
  flake = {
    # The servers' root disks are small (hypervisor-gpu's 49G filled up with 29 generations), so collect garbage
    # regularly and during builds.
    nixosModules.server-nix = {
      nix = {
        gc = {
          automatic = true;
          dates = "weekly";
          options = "--delete-older-than 14d";
        };
        # Collect garbage while copying or building a deploy instead of filling the disk.
        settings = {
          min-free = 3 * 1024 * 1024 * 1024;
          max-free = 8 * 1024 * 1024 * 1024;
        };
      };
    };
  };
}
