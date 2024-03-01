{...}: {
  imports = [
    ./hardware-configuration.nix
    (import ./disko.nix {})
  ];

  services.fprintd.enable = true; # use `fprintd-enroll` to add a fingerprint
  services.auto-cpufreq.enable = true;

  programs.bash.shellAliases = {
    nrs = "sudo nixos-rebuild switch --flake /etc/nixos#laptop";
    nrb = "sudo nixos-rebuild boot --flake /etc/nixos#laptop";
  };

  services.syncthing.settings = {
    devices.PC = {id = "3ZD7SFN-GAINOPT-26X2EVU-HYDPYOA-CCZLT26-Z6GVXQU-3KQLR36-VWAJEAT";};
    folders.Sync.devices = ["PC"];
  };

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It`s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "23.11"; # Did you read the comment?
}
