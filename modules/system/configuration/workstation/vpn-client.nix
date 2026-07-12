{ inputs, ... }: {
  flake = {
    nixosModules.vpn-client = {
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
