{pkgs, ...}: {
  services = {
    flatpak.enable = false;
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
