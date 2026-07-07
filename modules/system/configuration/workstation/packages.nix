{ self, ... }: {
  flake = {
    nixosModules.packages = { config, pkgs, ... }: {
      imports = [
        self.nixosModules.unfree
      ];

      allowedUnfreePackages = [
        config.programs.steam.package
      ];

      services = {
        mullvad-vpn.enable = true;
      };

      # System Packages
      environment.systemPackages = with pkgs; [
        git # Flakes use Git to pull dependencies from data sources, so Git must be installed first
        android-tools
      ];

      # Steam
      programs.steam = {
        enable = true;
        remotePlay.openFirewall = false; # Open ports in the firewall for Steam Remote Play
        dedicatedServer.openFirewall = false; # Open ports in the firewall for Source Dedicated Server
      };
    };
  };
}
