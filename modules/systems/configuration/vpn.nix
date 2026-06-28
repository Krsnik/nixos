{
  flake = {
    nixosModules.vpn = {
      services.tailscale = {
        enable = true;

        # To enable routing features.
        useRoutingFeatures = "client";
      };
    };
  };
}
