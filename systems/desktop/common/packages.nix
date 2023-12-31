{
  lib,
  pkgs,
  ...
}: {
  nixpkgs.config = {
    allowUnfree = false;
    allowUnfreePredicate = pkg:
      builtins.elem (lib.getName pkg) [
        "nvidia-x11"
        "nvidia-settings"
        "steam"
        "steam-original"
        "steam-run"
        "Oracle_VM_VirtualBox_Extension_Pack"
      ];
  };

  services = {
    flatpak.enable = true;
    mullvad-vpn.enable = true;
  };

  # System Packages
  environment.systemPackages = with pkgs; [
    git # Flakes use Git to pull dependencies from data sources, so Git must be installed first
  ];

  # Steam
  programs.steam = {
    enable = true;
    #  remotePlay.openFirewall = false; # Open ports in the firewall for Steam Remote Play
    #  dedicatedServer.openFirewall = false; # Open ports in the firewall for Source Dedicated Server
  };
}
