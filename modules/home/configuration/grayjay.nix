{ inputs, self, ... }:
let
  # Grayjay Sync: devices connect to each other on this port, else through FUTO's relay.
  syncPort = 12315;
in
{
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    # Grayjay desktop; settings, subscriptions and history sync with the phone through Grayjay Sync
    # (pair once: Settings → Sync on both devices).
    homeModules.grayjay = { pkgs, ... }: {
      imports = [ self.homeModules.unfree ];

      allowedUnfreePackageNames = [
        "grayjay"
        "grayjay-frontend"
        "grayjay-libcurlshim"
      ];

      home.packages = [ pkgs.grayjay ];
    };

    # Direct sync connections over the tailnet, where the phone is, too;
    # on any other network (e.g. public Wi-Fi) the port stays closed and sync goes through the relay.
    nixosModules.grayjay = {
      networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ syncPort ];
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      # Its data (Directories.cs: $XDG_DATA_HOME or ~/.local/share), including the sync keys and paired devices.
      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".local/share/Grayjay"
        ];
      };
    };
  };
}
