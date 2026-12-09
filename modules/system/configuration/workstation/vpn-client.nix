{ inputs, ... }: {
  flake = {
    nixosModules.vpn-client = { config, ... }: {
      topology.self.interfaces.tailscale0.physicalConnections = [
        (config.lib.topology.mkConnection "homebase" "tailscale0")
      ];

      services.tailscale = {
        enable = true;

        # To enable routing features.
        useRoutingFeatures = "client";
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist" = {
        directories = [
          "/var/lib/tailscale"
        ];
      };
    };
  };
}
