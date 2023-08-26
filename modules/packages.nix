{
  lib,
  pkgs,
  ...
}: {
  config = {
    nixpkgs.config.allowUnfree = false;
    nixpkgs.config.allowUnfreePredicate = pkg:
      builtins.elem (lib.getName pkg) [
        "nvidia-x11"
        "nvidia-settings"
        "steam"
        "steam-original"
        "steam-run"
        "Oracle_VM_VirtualBox_Extension_Pack"
      ];

    # Steam
    programs.steam = {
      enable = true;
      #  remotePlay.openFirewall = false; # Open ports in the firewall for Steam Remote Play
      #  dedicatedServer.openFirewall = false; # Open ports in the firewall for Source Dedicated Server
    };

    # System Packages
    environment.systemPackages = with pkgs; [
      git # Flakes use Git to pull dependencies from data sources, so Git must be installed first
      opentabletdriver
    ];
  };
}
