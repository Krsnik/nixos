{ inputs, self, ... }: {
  flake = {
    nixosModules.packages = { pkgs, ... }: {
      imports = [
        self.nixosModules.unfree
      ];

      allowedUnfreePackageNames = [
        "steam"
        "steam-unwrapped"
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

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".local/share/Steam"
        ];
      };
    };
  };
}
