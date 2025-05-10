{ ... }:
let
  # This port is used to not have to rely on a relay server.
  port = 41641;
in
{
  services.tailscale = {
    enable = true;

    inherit port;

    # To enable subnet routing.
    useRoutingFeatures = "server";
  };

  networking.firewall = {
    allowedUDPPorts = [ port ];
  };
}
