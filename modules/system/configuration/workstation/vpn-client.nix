{
  flake = {
    nixosModules.vpn-client = {
      services.tailscale = {
        enable = true;

        # To enable routing features.
        useRoutingFeatures = "client";
      };
    };
  };
}
